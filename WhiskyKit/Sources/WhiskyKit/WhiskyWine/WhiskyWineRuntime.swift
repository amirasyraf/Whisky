//
//  WhiskyWineRuntime.swift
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
import SemanticVersion

/// A pinned, checksummed download that makes up part of the Wine runtime
public struct RuntimeArtifact: Sendable {
    public let url: URL
    public let sha256: String
}

/// The Wine runtime installed into `Libraries`.
///
/// The original `data.getwhisky.app` host is gone, so the runtime is assembled from
/// upstream releases. Bump `version` whenever any artifact changes so existing
/// installs are offered the update.
public enum WhiskyWineRuntime {
    public static let version = SemanticVersion(3, 0, 3)

    /// Gcenx's binary distribution of Apple's Game Porting Toolkit (Wine 7.7 + D3DMetal)
    public static let wine = RuntimeArtifact(
        // swiftlint:disable:next line_length
        url: URL(string: "https://github.com/Gcenx/game-porting-toolkit/releases/download/Game-Porting-Toolkit-3.0-3/game-porting-toolkit-3.0-3.tar.xz")!,
        sha256: "d377683937340f914823dbb2e1252b329cbf834ff58907d0293db8cebf0e392e"
    )
    /// Path of the Wine tree inside the `wine` archive
    static let wineRootInArchive = "Game Porting Toolkit.app/Contents/Resources/wine"

    public static let dxvk = RuntimeArtifact(
        // swiftlint:disable:next line_length
        url: URL(string: "https://github.com/Gcenx/DXVK-macOS/releases/download/v1.10.3-20230507/dxvk-macOS-async-v1.10.3-20230507.tar.gz")!,
        sha256: "f67d99d0a8eeedd7d406b283a3df9f939b5965acb00efcb33d0c6235c195a516"
    )
    static let dxvkRootInArchive = "dxvk-macOS-async-v1.10.3-20230507"

    public static let winetricks = RuntimeArtifact(
        url: URL(string: "https://raw.githubusercontent.com/Winetricks/winetricks/20260125/src/winetricks")!,
        sha256: "431f82fc74000e6c864409f1d8fb495d696c03928808e3e8acffc45179312a7b"
    )

    public static let winetricksVerbs = RuntimeArtifact(
        url: URL(string: "https://raw.githubusercontent.com/Winetricks/winetricks/20260125/files/verbs/all.txt")!,
        sha256: "38bf03e1b7d621f8f41533c5d1da09d47dca99d78f87cb56e0437a1f9d8757b8"
    )
}
