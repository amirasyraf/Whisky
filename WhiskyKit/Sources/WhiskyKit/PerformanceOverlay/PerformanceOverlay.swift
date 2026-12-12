//
//  PerformanceOverlay.swift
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

import AppKit
import Foundation
import os.log

/// Shows CPU, GPU, memory, temperatures, fans and power over the game while a
/// bottle with ``BottleSettings/performanceOverlay`` runs.
///
/// The overlay is a floating window of its own, so it works the same with
/// every graphics backend; frame rate comes from the Metal HUD, which Metal
/// draws inside the game for D3DMetal, DXMT and DXVK alike. A launch starts
/// `WhiskyCmd overlay <bottle path>` as a separate process, so the overlay
/// also covers launches from app shortcuts, whose WhiskyCmd exits right after
/// starting the game. That process holds a per-bottle lock, so further
/// launches from the same bottle don't start a second overlay, and quits once
/// the bottle's wineserver is gone or the setting is turned off.
public enum PerformanceOverlay {
    private static let logger = Logger(subsystem: Bundle.whiskyBundleIdentifier, category: "PerformanceOverlay")

    /// Seconds between readings.
    static let sampleInterval: TimeInterval = 1
    /// Seconds between checks that the bottle still runs and still wants the overlay.
    static let lifecycleInterval: TimeInterval = 5

    static var stateFolder: URL {
        WhiskyWineInstaller.applicationFolder.appending(path: "PerformanceOverlay")
    }

    /// Called as a program from `bottle` is about to launch.
    @MainActor
    public static func programLaunching(bottle: Bottle) {
        guard bottle.settings.performanceOverlay else { return }
        guard let whiskyCmd = whiskyCmdURL() else {
            logger.error("WhiskyCmd not found; no performance overlay")
            return
        }
        let process = Process()
        process.executableURL = whiskyCmd
        process.arguments = ["overlay", bottle.url.path(percentEncoded: false)]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            logger.error("Could not start the performance overlay: \(error.localizedDescription)")
        }
    }

    /// WhiskyCmd itself when running inside it, otherwise the copy in the app's resources.
    static func whiskyCmdURL() -> URL? {
        if let executable = Bundle.main.executableURL, executable.lastPathComponent == "WhiskyCmd" {
            return executable
        }
        return Bundle.main.url(forResource: "WhiskyCmd", withExtension: nil)
    }

    /// Runs the overlay for the bottle at `bottleURL` until that bottle stops.
    /// Never returns; called by `WhiskyCmd overlay`.
    @MainActor
    public static func run(bottleURL: URL) -> Never {
        // When an app launched through LaunchServices exits (Whisky, or a
        // shortcut's WhiskyCmd), launchd sends SIGTERM to every process it
        // started; the overlay must outlive it (see GameMode.source).
        signal(SIGTERM, SIG_IGN)
        signal(SIGHUP, SIG_IGN)
        signal(SIGINT, SIG_IGN)

        guard acquireLock(id: bottleURL.lastPathComponent) else { exit(0) }

        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let host = Host(bottleURL: bottleURL)
        host.start()
        withExtendedLifetime(host) {
            application.run()
        }
        exit(0)
    }

    /// One overlay per bottle: the lock is held until the process exits.
    private static func acquireLock(id: String) -> Bool {
        do {
            try FileManager.default.createDirectory(at: stateFolder, withIntermediateDirectories: true)
        } catch {
            logger.error("Could not create the overlay state folder: \(error.localizedDescription)")
            return false
        }
        let path = stateFolder.appending(path: "\(id).lock").path(percentEncoded: false)
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { return false }
        // Left open on purpose; the kernel drops the lock when the process ends.
        return flock(descriptor, LOCK_EX | LOCK_NB) == 0
    }

    /// Whether the bottle at `bottleURL` still runs: its wineserver answers.
    static func isRunning(bottleURL: URL) -> Bool {
        let process = Process()
        process.executableURL = GameMode.wineserverURL
        process.arguments = ["-k0"]
        process.environment = ["WINEPREFIX": bottleURL.path(percentEncoded: false)]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return false
        }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    static func isEnabled(bottleURL: URL) -> Bool {
        let metadata = bottleURL.appending(path: "Metadata.plist")
        return (try? BottleSettings.decode(from: metadata))?.performanceOverlay ?? false
    }

    /// Whether the frontmost app is a Wine process, so the overlay only covers games.
    @MainActor
    static func wineIsFrontmost() -> Bool {
        guard let path = NSWorkspace.shared.frontmostApplication?.executableURL?.path(percentEncoded: false) else {
            return false
        }
        return path.hasPrefix(WhiskyWineInstaller.libraryFolder.path(percentEncoded: false))
    }

    // MARK: - Text

    /// The overlay's lines for `sample`.
    static func lines(for sample: PerformanceSample) -> [String] {
        var lines: [String] = []
        lines.append(row("CPU", percent(sample.cpuUsage), degrees(sample.cpuTemperature)))
        lines.append(row(
            "GPU", percent(sample.gpuUsage), degrees(sample.gpuTemperature), gigabytes(sample.gpuMemoryBytes)
        ))
        if let used = sample.memoryUsedBytes, let total = sample.memoryTotalBytes {
            lines.append(row("RAM", "\(gigabytes(used) ?? "–") / \(gigabytes(total) ?? "–")"))
        }
        if !sample.fanRPMs.isEmpty {
            lines.append(row("FAN", sample.fanRPMs.map { String(Int($0.rounded())) }.joined(separator: " / ") + " rpm"))
        }
        let power = sample.systemPowerWatts.map { "\(Int($0.rounded())) W" }
        let thermal = thermal(sample.thermalState)
        if power != nil || thermal != nil {
            lines.append(row("PWR", power, thermal))
        }
        return lines
    }

    private static func row(_ label: String, _ values: String?...) -> String {
        ([label.padding(toLength: 4, withPad: " ", startingAt: 0)] + values.compactMap(\.self))
            .joined(separator: "  ")
    }

    private static func percent(_ value: Double?) -> String {
        guard let value else { return "  –%" }
        let number = String(Int((value * 100).rounded()))
        return String(repeating: " ", count: max(0, 3 - number.count)) + number + "%"
    }

    private static func degrees(_ value: Double?) -> String? {
        value.map { "\(Int($0.rounded()))°C" }
    }

    private static func gigabytes(_ bytes: UInt64?) -> String? {
        bytes.map { String(format: "%.1f GB", Double($0) / 1_073_741_824) }
    }

    private static func thermal(_ state: ProcessInfo.ThermalState) -> String? {
        switch state {
        case .nominal: nil
        case .fair: "thermal: fair"
        case .serious: "thermal: THROTTLING"
        case .critical: "thermal: CRITICAL"
        @unknown default: nil
        }
    }

    // MARK: - Window

    @MainActor
    final class Host {
        private let bottleURL: URL
        private let sensors = SystemSensors()
        private let panel: NSPanel
        private let label: NSTextField
        private var timers: [Timer] = []

        init(bottleURL: URL) {
            self.bottleURL = bottleURL
            label = NSTextField(labelWithString: "")
            label.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
            label.textColor = .white
            label.maximumNumberOfLines = 0

            panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 240, height: 100),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            // Above the shielding window Wine uses when a game captures the display.
            panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

            let background = NSView()
            background.wantsLayer = true
            background.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.6).cgColor
            background.layer?.cornerRadius = 8
            label.translatesAutoresizingMaskIntoConstraints = false
            background.addSubview(label)
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: background.leadingAnchor, constant: 10),
                label.trailingAnchor.constraint(equalTo: background.trailingAnchor, constant: -10),
                label.topAnchor.constraint(equalTo: background.topAnchor, constant: 8),
                label.bottomAnchor.constraint(equalTo: background.bottomAnchor, constant: -8)
            ])
            panel.contentView = background
        }

        func start() {
            refresh()
            timers = [
                Timer.scheduledTimer(withTimeInterval: sampleInterval, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refresh() }
                },
                Timer.scheduledTimer(withTimeInterval: lifecycleInterval, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.checkLifecycle() }
                }
            ]
        }

        private func refresh() {
            guard wineIsFrontmost() else {
                panel.orderOut(nil)
                return
            }
            label.stringValue = lines(for: sensors.sample()).joined(separator: "\n")
            let size = panel.contentView?.fittingSize ?? .zero
            // Top left of the screen with the menu bar; the Metal HUD sits top right.
            if let screen = NSScreen.screens.first {
                let origin = NSPoint(x: screen.frame.minX + 12, y: screen.frame.maxY - size.height - 12)
                panel.setFrame(NSRect(origin: origin, size: size), display: true)
            }
            panel.orderFrontRegardless()
        }

        private func checkLifecycle() {
            guard isEnabled(bottleURL: bottleURL), isRunning(bottleURL: bottleURL) else {
                NSApplication.shared.terminate(nil)
                return
            }
        }
    }
}
