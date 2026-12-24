//
//  StaleCopiesTests.swift
//  Stale copies module tests.
//

import Foundation
@testable import SuperYap
import Testing

/// `StaleCopiesService` filtering — the running binary and anything in
/// `/Applications` survive; every other registered copy is unregistered
/// (`StaleCopies` doc, `scripts/dev-reset.sh` parity).
struct StaleCopiesTests {

    private let own = URL(fileURLWithPath: "/Applications/Super Yap.app")

    private func makeService(
        registered: [URL],
        unregistered: Lock<[URL]> = Lock([])
    ) -> StaleCopiesService {
        StaleCopiesService(
            registeredURLs: { registered },
            unregister: { url in unregistered.withLock { $0.append(url) } },
            ownURL: own
        )
    }

    /// Tiny lock box for capturing unregister calls off-actor.
    final class Lock<T>: @unchecked Sendable {

        var value: T
        private let lock = NSLock()

        init(_ value: T) {
            self.value = value
        }

        func withLock<R>(_ body: (inout T) -> R) -> R {
            lock.withLock { body(&value) }
        }

    }

    @Test("the running binary is never unregistered")
    func keepsOwn() async {
        let box = Lock<[URL]>([])
        let service = makeService(registered: [own], unregistered: box)
        await service.cleanStaleCopies()
        #expect(box.value.isEmpty)
    }

    @Test("copies under /Applications survive")
    func keepsApplications() async {
        let box = Lock<[URL]>([])
        let other = URL(fileURLWithPath: "/Applications/Old/Super Yap.app")
        let service = makeService(registered: [own, other], unregistered: box)
        await service.cleanStaleCopies()
        #expect(box.value.isEmpty)
    }

    @Test("registered copies elsewhere are unregistered")
    func unregistersStale() async {
        let box = Lock<[URL]>([])
        let stale = [
            URL(fileURLWithPath: "/Users/x/build/debug/Super Yap.app"),
            URL(fileURLWithPath: "/Users/x/Downloads/Super Yap.app")
        ]
        let service = makeService(registered: [own] + stale, unregistered: box)
        await service.cleanStaleCopies()
        #expect(box.value == stale.map(\.standardizedFileURL))
    }

    @Test("a normalized own path still survives")
    func normalizedOwn() async {
        let box = Lock<[URL]>([])
        // LaunchServices may hand back a path with ./ or symlinks.
        let weird = URL(fileURLWithPath: "/Applications/./Super Yap.app")
        let service = makeService(registered: [weird], unregistered: box)
        await service.cleanStaleCopies()
        #expect(box.value.isEmpty)
    }

}
