//
//  SoundFeedback.swift
//  Sound feedback module: The two cues `DictationCoordinator` plays around a user-driven.
//

import AudioToolbox
import AVFoundation

/// The two cues `DictationCoordinator` plays around a user-driven
/// recording (`docs/flows.md` "Sound on start and stop").
public enum SoundCue: Equatable, Sendable {

    /// Tink — the user started recording.
    case start
    /// Pop — the user stopped recording.
    case stop

}

/// Plays a system sound for a `SoundCue`. The coordinator holds this
/// seam; `FakeSoundPlayer` records calls in tests. Missing or
/// unloadable sounds are silent, never a crash.
public protocol SoundPlaying: Sendable {

    /// Plays `cue` once. Silent when the sound file is missing or the
    /// `playsSounds` setting is off (checked by the caller's seam).
    func play(_ cue: SoundCue)

}

/// AudioToolbox-backed player: `/System/Library/Sounds/Tink.aiff` on
/// start, `Pop.aiff` on stop. Sound IDs are created once at init —
/// `AudioServicesCreateSystemSoundID` is synchronous and cheap enough
/// for init-time creation (`docs/architecture.md`).
public final class SystemSoundPlayer: SoundPlaying {

    /// Sound IDs by cue — `nil` means the file could not be loaded.
    private let ids: [SoundCue: SystemSoundID]

    /// Creates the player, loading both cue sounds up front.
    public init() {
        var ids: [SoundCue: SystemSoundID] = [:]
        for (cue, name) in [(SoundCue.start, "Tink"), (SoundCue.stop, "Pop")] {
            let url = URL(fileURLWithPath: "/System/Library/Sounds/\(name).aiff")
            var id: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError {
                ids[cue] = id
            }
        }
        self.ids = ids
    }

    /// Plays the cue if its sound loaded — silent otherwise.
    public func play(_ cue: SoundCue) {
        guard let id = ids[cue] else { return }
        AudioServicesPlaySystemSound(id)
    }

}
