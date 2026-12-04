//
//  WhiskyWineInstaller.swift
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

import CryptoKit
import Foundation
import SemanticVersion

public class WhiskyWineInstaller {
    /// The Whisky application folder
    public static let applicationFolder = FileManager.default.urls(
        for: .applicationSupportDirectory, in: .userDomainMask
        )[0].appending(path: Bundle.whiskyBundleIdentifier)

    /// The folder of all the libfrary files
    public static let libraryFolder = applicationFolder.appending(path: "Libraries")

    /// URL to the installed `wine` `bin` directory
    public static let binFolder: URL = libraryFolder.appending(path: "Wine").appending(path: "bin")

    public static func isWhiskyWineInstalled() -> Bool {
        return whiskyWineVersion() != nil
    }

    /// Install the runtime from an already downloaded `WhiskyWineRuntime.wine` archive,
    /// fetching the remaining smaller artifacts. `Libraries` is only replaced on success.
    public static func install(from wineArchive: URL) async throws {
        let fileManager = FileManager.default
        defer { try? fileManager.removeItem(at: wineArchive) }

        try fileManager.createDirectory(at: applicationFolder, withIntermediateDirectories: true)
        let staging = applicationFolder.appending(path: "Libraries.staging")
        try? fileManager.removeItem(at: staging)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: staging) }

        let extracted = staging.appending(path: "extracted")
        try fileManager.createDirectory(at: extracted, withIntermediateDirectories: true)

        try verify(file: wineArchive, artifact: WhiskyWineRuntime.wine)
        try Tar.untar(tarBall: wineArchive, toURL: extracted)

        let libraries = staging.appending(path: "Libraries")
        try fileManager.createDirectory(at: libraries, withIntermediateDirectories: true)
        try fileManager.moveItem(
            at: extracted.appending(path: WhiskyWineRuntime.wineRootInArchive),
            to: libraries.appending(path: "Wine")
        )

        let dxvkArchive = try await download(WhiskyWineRuntime.dxvk, into: staging)
        try Tar.untar(tarBall: dxvkArchive, toURL: extracted)
        try fileManager.moveItem(
            at: extracted.appending(path: WhiskyWineRuntime.dxvkRootInArchive),
            to: libraries.appending(path: "DXVK")
        )

        let winetricks = try await download(WhiskyWineRuntime.winetricks, into: staging)
        try fileManager.moveItem(at: winetricks, to: libraries.appending(path: "winetricks"))
        try fileManager.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: libraries.appending(path: "winetricks").path
        )
        let verbs = try await download(WhiskyWineRuntime.winetricksVerbs, into: staging)
        try fileManager.moveItem(at: verbs, to: libraries.appending(path: "verbs.txt"))

        let versionData = try PropertyListEncoder().encode(WhiskyWineVersion(version: WhiskyWineRuntime.version))
        try versionData.write(to: libraries.appending(path: "WhiskyWineVersion").appendingPathExtension("plist"))

        if fileManager.fileExists(atPath: libraryFolder.path) {
            try fileManager.removeItem(at: libraryFolder)
        }
        try fileManager.moveItem(at: libraries, to: libraryFolder)
    }

    private static func download(_ artifact: RuntimeArtifact, into folder: URL) async throws -> URL {
        let (temporary, response) = try await URLSession(configuration: .ephemeral).download(from: artifact.url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw "Download of \(artifact.url.lastPathComponent) failed with HTTP \(http.statusCode)"
        }
        let destination = folder.appending(path: artifact.url.lastPathComponent)
        try FileManager.default.moveItem(at: temporary, to: destination)
        try verify(file: destination, artifact: artifact)
        return destination
    }

    private static func verify(file: URL, artifact: RuntimeArtifact) throws {
        let digest = try SHA256.hash(data: Data(contentsOf: file, options: .mappedIfSafe))
            .map { String(format: "%02x", $0) }.joined()
        guard digest == artifact.sha256 else {
            throw "Checksum mismatch for \(artifact.url.lastPathComponent): expected \(artifact.sha256), got \(digest)"
        }
    }

    public static func uninstall() {
        do {
            try FileManager.default.removeItem(at: libraryFolder)
        } catch {
            print("Failed to uninstall WhiskyWine: \(error)")
        }
    }

    public static func shouldUpdateWhiskyWine() async -> (Bool, SemanticVersion) {
        if let localVersion = whiskyWineVersion(), localVersion < WhiskyWineRuntime.version {
            return (true, WhiskyWineRuntime.version)
        }
        return (false, SemanticVersion(0, 0, 0))
    }

    public static func whiskyWineVersion() -> SemanticVersion? {
        do {
            let versionPlist = libraryFolder
                .appending(path: "WhiskyWineVersion")
                .appendingPathExtension("plist")

            let decoder = PropertyListDecoder()
            let data = try Data(contentsOf: versionPlist)
            let info = try decoder.decode(WhiskyWineVersion.self, from: data)
            return info.version
        } catch {
            print(error)
            return nil
        }
    }
}

struct WhiskyWineVersion: Codable {
    var version: SemanticVersion = SemanticVersion(1, 0, 0)
}
