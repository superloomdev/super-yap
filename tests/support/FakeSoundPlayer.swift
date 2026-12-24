//
//  FakeSoundPlayer.swift
//  Test support: `SoundPlaying` fake — records cues in order.
//

@testable import SuperYap

/// `SoundPlaying` fake — records cues in order.
final class FakeSoundPlayer: SoundPlaying, @unchecked Sendable {

    /// Cues played, in order.
    private(set) var cues: [SoundCue] = []

    func play(_ cue: SoundCue) {
        cues.append(cue)
    }

}
