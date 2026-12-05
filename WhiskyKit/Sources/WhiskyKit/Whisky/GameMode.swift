//
//  GameMode.swift
//  WhiskyKit
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

import Foundation
import os.log

/// Forces macOS Game Mode on while a bottle with ``BottleSettings/gameMode`` runs.
///
/// macOS enables Game Mode by itself only for a fullscreen app whose bundle
/// declares the games category. Wine's processes register as a bundle-less app
/// called "wine", so Game Mode never engages for Windows games, not even when
/// they are launched from a games-category shortcut. Apple's `gamepolicyctl`,
/// which ships with Xcode, can force the policy on without admin rights.
///
/// A launch from such a bottle sets the policy on and leaves a marker for the
/// bottle; a detached shell watcher removes the marker once the bottle's
/// wineserver is gone and puts the policy back to automatic when no marker is
/// left. Being detached, the watcher also covers launches from WhiskyCmd (app
/// shortcuts), which exits right after starting the program, and Whisky
/// quitting. Whisky only ever undoes a change it made: a policy the user had
/// already forced is left alone. ``reconcile()`` at app launch catches
/// watchers that never finished (a reboot, a killed watcher).
public enum GameMode {
    private static let logger = Logger(subsystem: Bundle.whiskyBundleIdentifier, category: "GameMode")

    /// Seconds between the watcher's wineserver probes.
    static let watchInterval = 30

    /// Name of the flag file recording that Whisky forced the policy on.
    static let ownedFlagName = "owned"

    /// Extension of the per-bottle marker files, which hold the bottle's path.
    static let markerExtension = "bottle"

    /// `gamepolicyctl`, or `nil` when Xcode isn't installed.
    public static let toolURL: URL? = locateTool()

    /// Whether Game Mode can be forced on this Mac.
    public static var isAvailable: Bool { toolURL != nil }

    static var stateFolder: URL {
        WhiskyWineInstaller.applicationFolder.appending(path: "GameMode")
    }

    static var wineserverURL: URL {
        WhiskyWineInstaller.binFolder.appending(path: "wineserver")
    }

    /// The Game Mode enablement policy, as `gamepolicyctl game-mode status` reports it.
    enum Policy: Equatable {
        case automatic
        case forcedOn
        case other
    }

    /// Called as a program from `bottle` is about to launch.
    ///
    /// Awaited by the launch, so a WhiskyCmd launch doesn't exit before the
    /// watcher is started. Takes two short `gamepolicyctl` runs.
    @MainActor
    public static func programLaunching(bottle: Bottle) async {
        guard bottle.settings.gameMode, let toolURL else { return }
        let prefix = bottle.url.path(percentEncoded: false)
        let id = bottle.url.lastPathComponent
        let script = Script(tool: toolURL, stateFolder: stateFolder, wineserver: wineserverURL)
        await Task.detached(priority: .userInitiated) {
            engage(tool: script.tool, prefix: prefix, id: id, stateFolder: script.stateFolder)
            script.watch(prefix: prefix, id: id)
        }.value
    }

    /// Restores the policy if Whisky forced it on and no Game Mode bottle is running anymore.
    public static func reconcile() {
        guard let toolURL else { return }
        Script(tool: toolURL, stateFolder: stateFolder, wineserver: wineserverURL).reconcile()
    }

    /// Records the bottle as running and forces the policy on, unless the user set it.
    static func engage(tool: URL, prefix: String, id: String, stateFolder: URL) {
        let fileManager = FileManager.default
        do {
            try fileManager.createDirectory(at: stateFolder, withIntermediateDirectories: true)
            try Data(prefix.utf8).write(
                to: stateFolder.appending(path: "\(id).\(markerExtension)"), options: .atomic
            )
        } catch {
            logger.error("Could not record the Game Mode bottle: \(error.localizedDescription)")
            return
        }

        guard let status = run(tool, ["game-mode", "status"]), status.exitCode == 0 else {
            logger.error("gamepolicyctl status failed")
            return
        }
        let owned = stateFolder.appending(path: ownedFlagName)
        switch parsePolicy(status.output) {
        case .automatic:
            guard let result = run(tool, ["game-mode", "set", "on"]), result.exitCode == 0 else {
                logger.error("gamepolicyctl could not force Game Mode on")
                return
            }
            fileManager.createFile(atPath: owned.path(percentEncoded: false), contents: nil)
            logger.info("Forced Game Mode on")
        case .forcedOn, .other:
            // Already forced on by an earlier launch (flag present) or set by the user.
            break
        }
    }

    static func parsePolicy(_ status: String) -> Policy {
        let plain = status.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
        if plain.contains("policy is currently automatic") { return .automatic }
        if plain.contains("forced always on") { return .forcedOn }
        return .other
    }

    /// Runs ``source`` as the detached watcher or as a one-off reconcile.
    /// Values travel as positional parameters, never interpolated into the script.
    struct Script {
        let tool: URL
        let stateFolder: URL
        let wineserver: URL
        var interval = GameMode.watchInterval
        /// Waits for the script to finish; tests only.
        var wait = false

        /// Waits for the bottle's wineserver to go away, then reconciles.
        func watch(prefix: String, id: String) {
            start(["watch", prefix, id])
        }

        func reconcile() {
            start(["reconcile", "", ""])
        }

        private func start(_ parameters: [String]) {
            let process = Process()
            process.executableURL = URL(filePath: "/bin/sh")
            process.arguments = [
                "-c", GameMode.source, "whisky-game-mode", tool.path(percentEncoded: false),
                stateFolder.path(percentEncoded: false), wineserver.path(percentEncoded: false), String(interval)
            ] + parameters
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                if wait { process.waitUntilExit() }
            } catch {
                GameMode.logger.error("Could not start the Game Mode script: \(error.localizedDescription)")
            }
        }
    }

    /// The watcher and reconciler. A marker whose bottle's wineserver is gone
    /// is stale; with no marker left, a policy Whisky forced goes back to automatic.
    ///
    /// When an app launched through LaunchServices exits (Whisky, or a shortcut
    /// once its WhiskyCmd exits), launchd sends SIGTERM to every process it
    /// started, even ones in their own process group, and follows up with
    /// nothing else. Ignoring it is what keeps the watcher alive to the end;
    /// `sleep` and the probe inherit the ignored disposition.
    static let source = """
    trap '' TERM HUP INT
    tool=$1 state=$2 ws=$3 interval=$4 mode=$5
    probe() { WINEPREFIX="$1" "$ws" -k0 >/dev/null 2>&1; }
    reconcile() {
        for marker in "$state"/*.bottle; do
            [ -f "$marker" ] || continue
            probe "$(cat "$marker")" || rm -f "$marker"
        done
        for marker in "$state"/*.bottle; do
            [ -f "$marker" ] && return 0
        done
        if [ -f "$state/owned" ]; then
            "$tool" game-mode set auto >/dev/null 2>&1 && rm -f "$state/owned"
        fi
        return 0
    }
    if [ "$mode" = watch ]; then
        while :; do
            sleep "$interval"
            probe "$6" || break
        done
        rm -f "$state/$7.bottle"
    fi
    reconcile
    """

    static func locateTool() -> URL? {
        var developerFolders: [String] = []
        // xcode-select only reports the folder; unlike xcrun it never offers
        // to install the command line tools.
        if let selected = run(URL(filePath: "/usr/bin/xcode-select"), ["-p"]), selected.exitCode == 0 {
            developerFolders.append(selected.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        developerFolders.append("/Applications/Xcode.app/Contents/Developer")
        for folder in developerFolders where !folder.isEmpty {
            let url = URL(filePath: folder).appending(path: "usr/bin/gamepolicyctl")
            if FileManager.default.isExecutableFile(atPath: url.path(percentEncoded: false)) {
                return url
            }
        }
        return nil
    }

    static func run(_ executable: URL, _ arguments: [String]) -> (exitCode: Int32, output: String)? {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(bytes: data, encoding: .utf8) ?? "")
    }
}
