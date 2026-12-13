// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Groups files that belong together by name, so they're decided together
/// and land in the same folder. Deliberately strict, because a wrong group
/// spreads one answer to unrelated files: shared words alone (such as your
/// own name in many file names) never make a group. Only these do:
/// - the same name in another format or as a backup ("x.pdf", "x.docx",
///   "x.backup-20260908-152947.pptx");
/// - a numbered set with the same start and end ("3_SQL_ERD_Exercise_1",
///   "5_SQL_Join Clauses_Exercise_5").
enum SeriesGrouper {
    private static let stopWords: Set<String> = ["a", "an", "and", "the", "of", "to", "for", "in", "on", "with", "copy"]
    private static let cameraWords: Set<String> = [
        "img", "dsc", "dscn", "dscf", "pxl", "mvimg", "vid", "mov", "image", "photo", "pic", "screenshot", "screen", "shot",
        "recording", "scan", "at", "pm", "am", "whatsapp", "signal", "telegram", "snapchat", "edited", "e",
    ]

    /// The name as tokens: lowercased words, every number as "#", without
    /// the extension, backup stamps, or filler words.
    static func tokens(_ fileName: String) -> [String] {
        var base = (fileName as NSString).deletingPathExtension
        if let range = base.range(of: #"[ ._-]?backup[ ._-]?\d{6,8}([ ._-]?\d{4,6})?$"#, options: [.regularExpression, .caseInsensitive]) {
            base.removeSubrange(range)
        }
        var tokens: [String] = []
        var current = ""
        var currentIsDigit = false
        func flush() {
            if !current.isEmpty { tokens.append(currentIsDigit ? "#" : current) }
            current = ""
        }
        for character in base.lowercased() {
            if character.isLetter || character.isNumber {
                if !current.isEmpty && character.isNumber != currentIsDigit { flush() }
                currentIsDigit = character.isNumber
                current.append(character)
            } else {
                flush()
            }
        }
        flush()
        let words = tokens.filter { !stopWords.contains($0) }
        // A name with no words ("0000314873", "12"), or only a camera's or
        // screenshot's words ("IMG_0063", "Screenshot … at …"), says
        // nothing about a series: shots in a row are of different things.
        // Only the very same name (in another format) matches it.
        let meaningful = words.filter { $0 != "#" && !cameraWords.contains($0) }
        return meaningful.isEmpty ? ["=" + base.lowercased()] : words
    }

    static func related(_ first: [String], _ second: [String]) -> Bool {
        guard !first.isEmpty, !second.isEmpty else { return false }
        if first == second { return true }
        let prefix = zip(first, second).prefix { $0 == $1 }.count
        let suffix = zip(first.reversed(), second.reversed()).prefix { $0 == $1 }.count
        let shared = Array(first.prefix(prefix)) + Array(first.suffix(min(suffix, first.count - prefix)))
        let words = shared.filter { $0 != "#" }.count
        let middles = (first.count - shared.count, second.count - shared.count)
        return prefix > 0 && suffix > 0 && shared.contains("#") && words >= 2 && max(middles.0, middles.1) <= 2
    }

    /// Groups in order of first appearance; each group keeps the input order.
    /// A file joins a group only if it relates to the group's first file, so
    /// groups can't grow by chaining.
    static func group(_ files: [FileInfo]) -> [[FileInfo]] {
        var groups: [(seed: [String], members: [FileInfo])] = []
        for file in files {
            let key = tokens(file.name)
            if let index = groups.firstIndex(where: { related($0.seed, key) }) {
                groups[index].members.append(file)
            } else {
                groups.append((key, [file]))
            }
        }
        return groups.map(\.members)
    }
}
