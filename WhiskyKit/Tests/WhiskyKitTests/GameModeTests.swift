//
//  GameModeTests.swift
//  WhiskyKitTests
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
import Testing
@testable import WhiskyKit

@Suite("Game Mode")
struct GameModeTests {
    /// A fake `gamepolicyctl` that keeps its policy in a file and logs its calls,
    /// a fake `wineserver` that reports a prefix as running while it holds a
    /// `running` file, and a state folder.
    struct Fixture {
        let root: URL
        let tool: URL
        let wineserver: URL
        let state: URL

        init() throws {
            root = FileManager.default.temporaryDirectory.appending(path: "GameModeTests-\(UUID().uuidString)")
            tool = root.appending(path: "gamepolicyctl")
            wineserver = root.appending(path: "wineserver")
            state = root.appending(path: "GameMode")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try write(tool, """
            #!/bin/sh
            dir=$(dirname "$0")
            echo "$*" >> "$dir/calls"
            case "$*" in
            "game-mode status")
                if [ -f "$dir/forced" ]; then
                    printf 'Game mode is \\033[0;32mon\\033[0;0m.\\n'
                    echo "Game mode enablement policy is currently disabled. Game mode is forced always on."
                else
                    echo "Game mode enablement policy is currently automatic. The system must meet all requirements."
                fi ;;
            "game-mode set on") touch "$dir/forced" ;;
            "game-mode set auto") rm -f "$dir/forced" ;;
            esac
            """)
            try write(wineserver, """
            #!/bin/sh
            [ -f "$WINEPREFIX/running" ]
            """)
        }

        private func write(_ url: URL, _ contents: String) throws {
            try Data(contents.utf8).write(to: url)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }

        func bottle(_ name: String, running: Bool) throws -> URL {
            let url = root.appending(path: name)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            if running { FileManager.default.createFile(atPath: url.appending(path: "running").path, contents: nil) }
            return url
        }

        func stop(_ bottle: URL) throws {
            try FileManager.default.removeItem(at: bottle.appending(path: "running"))
        }

        var forced: Bool { FileManager.default.fileExists(atPath: root.appending(path: "forced").path) }
        var owned: Bool { FileManager.default.fileExists(atPath: state.appending(path: "owned").path) }
        var calls: [String] {
            ((try? String(contentsOf: root.appending(path: "calls"), encoding: .utf8)) ?? "")
                .split(separator: "\n").map(String.init)
        }

        func engage(_ bottle: URL) {
            GameMode.engage(tool: tool, prefix: bottle.path, id: bottle.lastPathComponent, stateFolder: state)
        }

        var script: GameMode.Script {
            GameMode.Script(tool: tool, stateFolder: state, wineserver: wineserver, interval: 0, wait: true)
        }

        /// Runs the watcher to completion; the bottle must already be stopped.
        func watch(_ bottle: URL) {
            script.watch(prefix: bottle.path, id: bottle.lastPathComponent)
        }

        func reconcile() {
            script.reconcile()
        }
    }

    @Test("Status output maps to a policy, colour codes and all")
    func parsesPolicy() {
        #expect(GameMode.parsePolicy(
            "Game mode is \u{1B}[0;31moff\u{1B}[0;0m.\nGame mode enablement policy is currently automatic."
        ) == .automatic)
        #expect(GameMode.parsePolicy(
            "Game mode enablement policy is currently disabled. Game mode is forced always on."
        ) == .forcedOn)
        #expect(GameMode.parsePolicy("Game mode enablement policy is currently disabled.") == .other)
    }

    @Test("Forces Game Mode on at launch and restores automatic once the bottle stops")
    func forcesAndRestores() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let bottle = try fixture.bottle("A", running: true)

        fixture.engage(bottle)
        #expect(fixture.forced)
        #expect(fixture.owned)

        try fixture.stop(bottle)
        fixture.watch(bottle)
        #expect(!fixture.forced)
        #expect(!fixture.owned)
        #expect(fixture.calls.last == "game-mode set auto")
    }

    @Test("Keeps Game Mode on while another Game Mode bottle still runs")
    func waitsForOtherBottles() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let first = try fixture.bottle("A", running: true)
        let second = try fixture.bottle("B", running: true)

        fixture.engage(first)
        fixture.engage(second)
        #expect(fixture.calls.filter { $0 == "game-mode set on" }.count == 1)

        try fixture.stop(first)
        fixture.watch(first)
        #expect(fixture.forced)

        try fixture.stop(second)
        fixture.watch(second)
        #expect(!fixture.forced)
    }

    @Test("Leaves a policy the user forced alone")
    func respectsUserPolicy() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        FileManager.default.createFile(atPath: fixture.root.appending(path: "forced").path, contents: nil)
        let bottle = try fixture.bottle("A", running: true)

        fixture.engage(bottle)
        #expect(!fixture.owned)

        try fixture.stop(bottle)
        fixture.watch(bottle)
        #expect(fixture.forced)
        #expect(!fixture.calls.contains("game-mode set auto"))
    }

    @Test("Reconcile restores what a watcher that never finished left behind")
    func reconcilesStaleMarkers() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let bottle = try fixture.bottle("A", running: true)
        fixture.engage(bottle)

        // The watcher died (say, a reboot) and the bottle is no longer running.
        try fixture.stop(bottle)
        fixture.reconcile()
        #expect(!fixture.forced)
        #expect(!fixture.owned)
        #expect(!FileManager.default.fileExists(atPath: fixture.state.appending(path: "A.bottle").path))
    }

    @Test("Reconcile keeps Game Mode on for a bottle that is still running")
    func reconcileKeepsRunningBottles() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let bottle = try fixture.bottle("A", running: true)
        fixture.engage(bottle)

        fixture.reconcile()
        #expect(fixture.forced)
        #expect(fixture.owned)
    }

    @Test("Bottle paths with spaces and quotes reach the probe intact")
    func hostilePaths() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let bottle = try fixture.bottle("My 'Game' $HOME; bottle", running: true)
        fixture.engage(bottle)

        fixture.reconcile()
        #expect(fixture.forced)

        try fixture.stop(bottle)
        fixture.watch(bottle)
        #expect(!fixture.forced)
    }
}
