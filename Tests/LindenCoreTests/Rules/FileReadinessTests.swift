// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import LindenCore

@Suite("FileReadiness: never touch a file that is still being written")
struct FileReadinessTests {
    func make(_ name: String, in tmp: TempDir, bytes: Int = 10) throws -> URL {
        let url = tmp.url.appendingPathComponent(name)
        try Data(repeating: 65, count: bytes).write(to: url)
        return url
    }

    @Test("An ordinary file is ready")
    func ordinaryFile() throws {
        let tmp = try TempDir()
        #expect(!FileReadiness.isBusy(try make("report.pdf", in: tmp)))
    }

    @Test("Finder marks files it is still copying with a 1946 creation date")
    func finderBusyDate() throws {
        let tmp = try TempDir()
        let url = try make("big.mov", in: tmp)
        try FileManager.default.setAttributes([.creationDate: FileReadiness.finderBusyDate], ofItemAtPath: url.path)
        #expect(FileReadiness.isBusy(url))
    }

    @Test("Browser partial-download files are busy", arguments: ["a.zip.crdownload", "a.part", "a.download", "a.partial", "a.opdownload"])
    func partialDownloads(name: String) throws {
        let tmp = try TempDir()
        #expect(FileReadiness.isBusy(try make(name, in: tmp)))
    }

    @Test("Firefox reserves the final name with an empty file next to <name>.part")
    func firefoxPlaceholder() throws {
        let tmp = try TempDir()
        let placeholder = try make("setup.dmg", in: tmp, bytes: 0)
        #expect(!FileReadiness.isBusy(placeholder))   // empty alone is fine
        _ = try make("setup.dmg.part", in: tmp)
        #expect(FileReadiness.isBusy(placeholder))
    }
}
