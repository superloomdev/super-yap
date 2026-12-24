//
//  FakeFileRevealer.swift
//  Recorded-call `FileRevealing` for tests.
//

import Foundation
@testable import SuperYap

/// `FileRevealing` fake — remembers the URLs it was asked to show.
final class FakeFileRevealer: FileRevealing, @unchecked Sendable {

    /// `reveal` calls, in order.
    private(set) var revealed: [URL] = []

    func reveal(url: URL) {
        revealed.append(url)
    }

}
