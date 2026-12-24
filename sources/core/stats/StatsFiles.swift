//
//  StatsFiles.swift
//  Stats module: Splits persisted stats across counts and history JSON files.
//

import Foundation

/// `Counts` keys — top-level because `CodingKeys` nested two deep
/// trips the nesting limit.
private enum StatsCountsCodingKeys: String, CodingKey {

    case totals, dailyWords

}

/// The three paths behind `StatsStore`: `stats.json` holds the numeric
/// counts only, `history.json` the recent utterances (including kept-audio
/// references), and `.stats-transaction.json` a full-snapshot journal
/// that exists only mid-write or mid-migration. The journal is replay
/// safe because stores write whole replacement snapshots, never deltas.
struct StatsFiles {

    /// App-support directory holding all three files.
    let directory: URL

    /// `stats.json` — numeric `totals` and `dailyWords` only.
    var countsURL: URL {
        directory.appendingPathComponent("stats.json")
    }

    /// `history.json` — the `recent` utterances only.
    var historyURL: URL {
        directory.appendingPathComponent("history.json")
    }

    /// `.stats-transaction.json` — journal; absent once a write finishes.
    var transactionURL: URL {
        directory.appendingPathComponent(".stats-transaction.json")
    }

    /// The counts half of the split; missing keys keep the old empty
    /// defaults so a valid file that lacks one still decodes.
    private struct Counts: Codable {

        let totals: StatsStore.Totals
        let dailyWords: [String: Int]

        init(totals: StatsStore.Totals, dailyWords: [String: Int]) {
            self.totals = totals
            self.dailyWords = dailyWords
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: StatsCountsCodingKeys.self)
            totals = try container.decodeIfPresent(StatsStore.Totals.self, forKey: .totals)
                ?? StatsStore.Totals(words: 0)
            dailyWords = try container.decodeIfPresent([String: Int].self, forKey: .dailyWords) ?? [:]
        }

    }

    /// The history half of the split — also decodes a legacy combined
    /// `stats.json` so its `recent` can migrate.
    private struct History: Codable {

        let recent: [Utterance]

    }

    /// Loads the persisted state. A leftover journal wins and is
    /// finished first; a legacy combined `stats.json` (one that still
    /// carries `recent`) migrates into the split files once.
    func load() -> StatsStore.File {
        // A pending journal is a complete snapshot — finish it, then use it.
        if let pending = read(StatsStore.File.self, from: transactionURL) {
            try? finish(pending)
            return pending
        }
        let counts = read(Counts.self, from: countsURL)
        let history = read(History.self, from: historyURL)
        let legacy = read(History.self, from: countsURL)
        let file = StatsStore.File(
            recent: history?.recent ?? legacy?.recent ?? [],
            totals: counts?.totals ?? .init(words: 0),
            dailyWords: counts?.dailyWords ?? [:]
        )
        // A combined stats.json migrates once — the rewrite drops `recent`.
        if legacy != nil {
            try? save(file)
        }
        return file
    }

    /// Persists a whole snapshot: journal first, then both files.
    func save(_ file: StatsStore.File) throws {
        try write(file, to: transactionURL)
        try finish(file)
    }

    /// Decodes the newest available counts into a deferred write — the
    /// returned closure rewrites `stats.json` counts-only and never
    /// decodes or retains transcript history. An unreadable source
    /// throws during preparation, before cleanup. The journal wins over
    /// `stats.json` when one is pending — it is the newer snapshot.
    func prepareCountsForCleanUpgrade() throws -> () throws -> Void {
        let fileManager = FileManager.default
        let source = fileManager.fileExists(atPath: transactionURL.path)
            ? transactionURL : countsURL
        guard fileManager.fileExists(atPath: source.path) else { return {} }
        let counts = try Self.decoder.decode(Counts.self, from: Data(contentsOf: source))
        return { try write(counts, to: countsURL) }
    }

    /// Completes a journaled write — replayable because each write is a
    /// whole replacement snapshot, never a delta.
    private func finish(_ file: StatsStore.File) throws {
        try write(History(recent: file.recent), to: historyURL)
        try write(Counts(totals: file.totals, dailyWords: file.dailyWords), to: countsURL)
        try FileManager.default.removeItem(at: transactionURL)
    }

    /// Decodes a file; a missing or corrupt file yields nil.
    private func read<Value: Decodable>(_ type: Value.Type, from url: URL) -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? Self.decoder.decode(type, from: data)
    }

    /// Encodes and writes atomically (write-then-rename).
    private func write(_ value: some Encodable, to url: URL) throws {
        try Self.encoder.encode(value).write(to: url, options: .atomic)
    }

    /// ISO-8601 dates and sorted keys keep the files human-readable.
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

}
