// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import LindenCore

@Suite("FileInfo: what a scan records about one entry")
struct FileInfoTests {
    @Test("A scanned file carries the dates the volume records")
    func scanDates() throws {
        let tmp = try TempDir()
        let file = tmp.url.appendingPathComponent("invoice.pdf")
        try Data("x".utf8).write(to: file)

        let info = try FileInfo.read(file)
        #expect(info.type == .regularFile)
        #expect(info.added != nil, "the volume should record when the file was added to the folder")
        #expect(info.created <= Date())
        if let opened = info.lastOpened {
            #expect(opened <= Date())
        }
    }
}
