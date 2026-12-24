//
//  StaleCopies.swift
//  Stale copies module: Unregisters stale copies of the app from LaunchServices at launch.
//

import Foundation

/// Unregisters stale copies of the app from LaunchServices at launch.
///
/// Every ad-hoc rebuild is a new TCC identity (decision 0005), so old
/// binaries linger as dead "Super Yap" entries everywhere
/// LaunchServices surfaces apps: Finder's Open With, Spotlight, and the
/// "app is already installed" confusion behind plan 003's WP2. The app
/// cleans its own past at every launch: each registered copy whose path
/// isn't the running binary and isn't under `/Applications` is
/// unregistered (`lsregister -u`, same mechanism as
/// `scripts/dev-reset.sh`). Copies in `/Applications` are left alone —
/// the user may deliberately keep them.
///
/// TCC rows cannot be cleaned the same way: `tccutil` works at
/// bundle-id granularity, so resetting it from inside the app would
/// wipe the app's own fresh grants too. Stale permission rows are a
/// signing problem, solvable only by stable signing.
public protocol StaleCopyCleaning: Sendable {

    /// Unregisters every stale copy of the app. Never throws — cleanup
    /// failure must not affect startup.
    func cleanStaleCopies() async

}
