// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Testing
@testable import LindenCore

@Suite("FolderName: validating folder names proposed by the model or a user")
struct FolderNameTests {
    @Test("Plain names pass through", arguments: ["Invoices", "Tax 2026", "Photos - March", "Café receipts", "日本語"])
    func acceptsPlainNames(name: String) throws {
        #expect(try FolderName.validate(name) == name)
    }

    @Test("Surrounding whitespace is trimmed")
    func trimsWhitespace() throws {
        #expect(try FolderName.validate("  Invoices \n") == "Invoices")
    }

    @Test("Empty or whitespace-only names are rejected", arguments: ["", "   ", "\n\t"])
    func rejectsEmpty(name: String) {
        #expect(throws: FolderNameError.empty) { try FolderName.validate(name) }
    }

    @Test("Path separators are rejected", arguments: ["a/b", "/etc", "a:b", "a\\b"])
    func rejectsSeparators(name: String) {
        #expect(throws: FolderNameError.pathSeparator) { try FolderName.validate(name) }
    }

    @Test("Dot names are rejected", arguments: [".", ".."])
    func rejectsTraversal(name: String) {
        #expect(throws: FolderNameError.traversal) { try FolderName.validate(name) }
    }

    @Test("Hidden names are rejected", arguments: [".ssh", ".git", ".DS_Store"])
    func rejectsHidden(name: String) {
        #expect(throws: FolderNameError.hidden) { try FolderName.validate(name) }
    }

    @Test("A leading tilde is rejected so the name can't be read as a home path")
    func rejectsTilde() {
        #expect(throws: FolderNameError.homeReference) { try FolderName.validate("~root") }
    }

    @Test("Control characters are rejected", arguments: ["bad\u{0}name", "bad\u{7}name", "bad\u{1B}name"])
    func rejectsControlCharacters(name: String) {
        #expect(throws: FolderNameError.invalidCharacter) { try FolderName.validate(name) }
    }

    @Test("Bidirectional override characters are rejected (spoofed names)",
          arguments: ["evil\u{202E}fdp", "a\u{2066}b", "x\u{200F}y"])
    func rejectsBidiOverrides(name: String) {
        #expect(throws: FolderNameError.invalidCharacter) { try FolderName.validate(name) }
    }

    @Test("Names over the length limit are rejected")
    func rejectsTooLong() {
        let name = String(repeating: "a", count: FolderName.maxLength + 1)
        #expect(throws: FolderNameError.tooLong) { try FolderName.validate(name) }
    }

    @Test("A name exactly at the limit is accepted")
    func acceptsMaxLength() throws {
        let name = String(repeating: "a", count: FolderName.maxLength)
        #expect(try FolderName.validate(name) == name)
    }

    @Test("Names are normalized to NFC so look-alike spellings match")
    func normalizesUnicode() throws {
        let decomposed = "Cafe\u{301}"   // e + combining acute
        #expect(try FolderName.validate(decomposed) == "Caf\u{E9}")
    }
}
