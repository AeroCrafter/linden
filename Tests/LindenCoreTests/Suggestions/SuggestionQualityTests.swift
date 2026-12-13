// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import LindenCore

@Suite("SeriesGrouper: related files are decided together")
struct SeriesGrouperTests {
    func groups(_ names: [String]) -> [[String]] {
        SeriesGrouper.group(names.map { fakeFile($0) }).map { $0.map(\.name) }
    }

    @Test("Numbered exercises from one course form one group")
    func exercises() {
        let names = ["3_SQL_ERD_Exercise_1.pdf", "4_SQL_Commands_Exercise_3.pdf", "4_SQL_Commands_Exercise_4.docx",
                     "5_SQL_Join Clauses_Exercise_5.pdf", "1_License to Reside - Alex - Signed.pdf"]
        #expect(groups(names) == [Array(names.prefix(4)), [names[4]]])
    }

    @Test("Backups group with their original")
    func backups() {
        let names = ["0_Presentation of the course.pptx", "0_Presentation of the course.backup-20260908-152947.pptx",
                     "0_Presentation of the course.backup-20260908-180208.pptx"]
        #expect(groups(names) == [names])
    }

    @Test("A person's name in many file names doesn't chain unrelated files together")
    func sharedPersonName() {
        let names = ["Alex Morgan Lee - CV.pdf", "Alex Morgan Lee.pdf", "Alex - Resume.pdf",
                     "MNA1129_Individual_Assignment_Alex_Morgan_Lee.pdf", "ALEX MORGAN LEE XDB2VJ 09JUN 0900 DUB.pdf",
                     "Alex Lee - TRL NDA.docx", "Alex Lee - TRL Independent Contractor Agreement.docx"]
        #expect(groups(names).allSatisfy { $0.count == 1 })
    }

    @Test("The same document in two formats is one group")
    func formatTwins() {
        #expect(groups(["Assignment_Alex.docx", "Assignment_Alex.pdf"]).count == 1)
    }

    @Test("Unrelated files stay apart, even with a shared word")
    func unrelated() {
        let names = ["10_Introduction to Python.pdf", "Introduction to Accounting.pdf", "invoice-acme.pdf", "notes.txt"]
        #expect(groups(names).count == 4)
    }
}

@Suite("Folder name snapping: near-duplicates of existing folders")
struct FolderSnapTests {
    let existing = ["files_extraction", "sql", "PROJECT MANAGEMENT FOUNDATIONS", "agvance-deploy"]

    @Test("Variants of an existing name use the existing folder",
          arguments: [("files_extraction_new", "files_extraction"), ("Files Extraction", "files_extraction"),
                      ("SQL", "sql"), ("Project Management Foundations", "PROJECT MANAGEMENT FOUNDATIONS")])
    func snaps(proposed: String, expected: String) {
        #expect(SuggestionEngine.snap(proposed, to: existing) == expected)
    }

    @Test("Genuinely new names are left alone", arguments: ["Housing", "Python", "Job Applications", "Deployments"])
    func newNames(proposed: String) {
        #expect(SuggestionEngine.snap(proposed, to: existing) == nil)
    }
}

@Suite("SuggestionEngine: Linden, not the model, decides how confident to be")
struct SuggestionConfidenceTests {
    let fixture: ExecutionFixture

    init() throws {
        fixture = try ExecutionFixture()
        let sql = fixture.root.appendingPathComponent("sql")
        try FileManager.default.createDirectory(at: sql, withIntermediateDirectories: false)
        try fixture.write("1_SQL_Intro_Exercise_1.pdf", in: sql)
    }

    func suggest(with suggester: ScriptedSuggester) async throws -> Suggestion? {
        try await SuggestionEngine(suggester: suggester).suggest(root: fixture.root, rules: []).suggestions.first
    }

    @Test("The model sees what is inside each existing folder")
    func folderProfiles() async throws {
        try fixture.write("x.txt")
        let suggester = ScriptedSuggester { _, folders in
            #expect(folders == [FolderProfile(name: "sql", sampleNames: ["1_SQL_Intro_Exercise_1.pdf"])])
            return FolderProposal(folder: "sql", confidence: .high, reason: "")
        }
        _ = try await SuggestionEngine(suggester: suggester).suggest(root: fixture.root, rules: [])
    }

    @Test("A series is asked about once and lands in one folder")
    func seriesAskedOnce() async throws {
        for name in ["3_SQL_ERD_Exercise_1.txt", "4_SQL_Commands_Exercise_3.txt", "5_SQL_Join Clauses_Exercise_5.txt"] {
            try fixture.write(name)
        }
        let suggester = ScriptedSuggester { file, _ in
            #expect(file.relatedNames.count == 2)
            return FolderProposal(folder: "sql", confidence: .high, reason: "")
        }
        let result = try await SuggestionEngine(suggester: suggester).suggest(root: fixture.root, rules: [])
        #expect(suggester.asked.count == 1)
        #expect(Set(result.suggestions.map(\.folderName)) == ["sql"])
        #expect(result.suggestions.count == 3)
    }

    @Test("An existing folder is high only when the second check agrees")
    func confirmedIsHigh() async throws {
        try fixture.write("x.txt")
        let suggester = ScriptedSuggester({ _, _ in FolderProposal(folder: "sql", confidence: .high, reason: "") },
                                          confirm: { _, _ in true })
        let suggestion = try #require(try await suggest(with: suggester))
        #expect(suggestion.confidence == .high)
    }

    @Test("If the second check disagrees, the suggestion is low and says so")
    func rejectedIsLow() async throws {
        try fixture.write("lease.txt")
        let suggester = ScriptedSuggester({ _, _ in FolderProposal(folder: "sql", confidence: .high, reason: "Fits.") },
                                          confirm: { _, _ in false })
        let suggestion = try #require(try await suggest(with: suggester))
        #expect(suggestion.confidence == .low)
        #expect(suggestion.reason.hasPrefix("Linden's check doubts"))
    }

    @Test("Without a second check, an existing folder is at most medium")
    func unverifiedIsMedium() async throws {
        try fixture.write("x.txt")
        let suggester = ScriptedSuggester { _, _ in FolderProposal(folder: "sql", confidence: .high, reason: "") }
        let suggestion = try #require(try await suggest(with: suggester))
        #expect(suggestion.confidence == .medium)
    }

    @Test("A new folder is at most medium")
    func newFolderIsMedium() async throws {
        try fixture.write("lease.txt")
        let suggester = ScriptedSuggester({ _, _ in FolderProposal(folder: "Housing", confidence: .high, reason: "") },
                                          confirm: { _, _ in true })
        let suggestion = try #require(try await suggest(with: suggester))
        #expect(suggestion.isNewFolder && suggestion.confidence == .medium)
    }

    @Test("A new folder suggested earlier in a run is offered for later files")
    func newFoldersShared() async throws {
        try fixture.write("alpha-cv.txt")
        try fixture.write("zulu-resume.txt")
        let offered = Counter()
        let suggester = ScriptedSuggester({ file, folders in
            // Whichever file comes second is offered the first one's folder.
            if let resumes = folders.first(where: { $0.name == "Resumes" }) {
                #expect(resumes.sampleNames.count == 1 && resumes.sampleNames != [file.name])
                offered.append(1)
            }
            return FolderProposal(folder: "Resumes", confidence: .medium, reason: "")
        }, confirm: { _, _ in true })
        let result = try await SuggestionEngine(suggester: suggester).suggest(root: fixture.root, rules: [])
        #expect(offered.values.count >= 1)
        #expect(result.suggestions.map(\.folderName) == ["Resumes", "Resumes"])
        #expect(result.suggestions.map(\.isNewFolder) == [true, true])
        #expect(result.suggestions.map(\.confidence) == [.medium, .medium])
    }

    @Test("A near-duplicate new name goes to the existing folder")
    func snapping() async throws {
        try fixture.write("x.txt")
        let suggester = ScriptedSuggester({ _, _ in FolderProposal(folder: "SQL_new", confidence: .high, reason: "") },
                                          confirm: { _, _ in true })
        let suggestion = try #require(try await suggest(with: suggester))
        #expect(suggestion.folderName == "sql" && !suggestion.isNewFolder)
    }
}
