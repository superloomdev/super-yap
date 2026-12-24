//
//  SmokeTests.swift
//  Smoketests.swift module tests.
//

@testable import SuperYap
import Testing

/// Sanity coverage for the test scaffolding itself.
struct SmokeTests {

    @Test("test clock reports the advanced time")
    func advanceMovesNow() {
        let clock = TestClock()
        clock.advance(by: .seconds(5))
        #expect(clock.now() == .seconds(5))
    }

    @Test("test clock resumes a sleeper at its deadline")
    func sleeperResumes() async throws {
        let clock = TestClock()
        let sleeper = Task { try await clock.sleep(for: .seconds(1)) }
        await clock.waitForSleepers()
        clock.advance(by: .seconds(1))
        try await sleeper.value
    }

    @Test("test clock resumes a zero-duration sleep immediately")
    func zeroSleepResumes() async throws {
        let clock = TestClock()
        clock.advance(by: .seconds(10))
        try await clock.sleep(for: .zero)
    }

}
