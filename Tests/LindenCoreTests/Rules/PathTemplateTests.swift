// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import LindenCore

@Suite("PathTemplate: folder templates like \"Invoices/{year}/{month}\"")
struct PathTemplateTests {
    // Created 2026-11-05 (Q4) in UTC.
    let file = fakeFile("scan.PDF", created: Date(timeIntervalSince1970: 1_793_872_800))

    func expand(_ template: String) throws -> [String] {
        try PathTemplate.expand(template, for: file, calendar: utcCalendar)
    }

    @Test("Plain folders split on slashes")
    func plain() throws {
        #expect(try expand("Work/Invoices") == ["Work", "Invoices"])
    }

    @Test("Tokens use the file's creation date, extension, and kind")
    func tokens() throws {
        #expect(try expand("{year}/{month}/{day}") == ["2026", "11", "05"])
        #expect(try expand("{year} - Q{quarter}") == ["2026 - Q4"])
        #expect(try expand("By type/{kind}/{ext}") == ["By type", "PDFs", "pdf"])
    }

    @Test("A trailing slash is allowed, empty segments in the middle are not")
    func emptySegments() throws {
        #expect(try expand("Work/") == ["Work"])
        #expect(throws: PathTemplateError.emptySegment) { try expand("Work//2026") }
        #expect(throws: PathTemplateError.emptySegment) { try expand("") }
    }

    @Test("Unknown tokens are reported, not left in folder names")
    func unknownToken() {
        #expect(throws: PathTemplateError.unknownToken("hour")) { try expand("{hour}") }
    }

    @Test("Every segment is validated, so templates can't climb out", arguments: ["../x", "a/../../b", "a/.hidden", "/etc", "~/x"])
    func traversal(template: String) {
        #expect(throws: (any Error).self) { try expand(template) }
    }
}
