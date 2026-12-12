// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

/// What the model is told about one file. Deliberately small.
public struct FileSample: Sendable, Equatable {
    public let name: String
    public let kind: FileKind
    public let size: Int64
    public let created: Date
    /// Opening text of text files and PDFs, cleaned; nil for anything else.
    public let excerpt: String?
}

public enum SuggestionConfidence: String, Sendable, Codable, Comparable, CaseIterable {
    case low, medium, high

    public static func < (lhs: Self, rhs: Self) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!   // swiftlint:disable:this force_unwrapping
    }
}

/// The model's raw answer. Untrusted until `SuggestionEngine` validates it.
public struct FolderProposal: Sendable, Equatable {
    public let folder: String
    public let confidence: SuggestionConfidence
    public let reason: String

    public init(folder: String, confidence: SuggestionConfidence, reason: String) {
        self.folder = folder
        self.confidence = confidence
        self.reason = reason
    }
}

/// Anything that can propose a folder for a file: Apple's on-device model
/// in the app, a scripted fake in tests.
public protocol FolderSuggester: Sendable {
    func propose(for file: FileSample, existingFolders: [String]) async throws -> FolderProposal
}

/// A validated proposal, ready for the user to approve or dismiss.
public struct Suggestion: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let source: URL
    public let snapshot: FileSnapshot
    /// A single, validated folder name directly inside the watched folder.
    public let folderName: String
    public let isNewFolder: Bool
    /// The exact, conflict-free destination file URL.
    public let destination: URL
    public let confidence: SuggestionConfidence
    public let reason: String

    /// The approved suggestion as an ordinary planned step, so it gets every
    /// safety check the rules get (snapshot re-check, no overwrite, no links).
    public func plannedStep(root: URL) -> PlannedStep {
        PlannedStep(source: source, ruleID: id, ruleName: "AI suggestion", operation: .move(to: destination),
                    sourceSnapshot: snapshot, boundary: root.standardizedFileURL.resolvingSymlinksInPath())
    }
}

public struct SuggestionProblem: Sendable, Hashable {
    public let url: URL
    public let message: String
}

public struct SuggestionResult: Sendable, Equatable {
    public var suggestions: [Suggestion] = []
    public var problems: [SuggestionProblem] = []
}

/// Asks the model about files no rule matches, then treats every answer as
/// untrusted: one folder name, validated by `FolderName`, resolved by
/// `PathConfinement` (inside the watched folder, never through a link), and a
/// destination name that never overwrites. Moves nothing by itself.
public struct SuggestionEngine: Sendable {
    public let suggester: any FolderSuggester
    /// Most files asked about per run; the on-device model takes a second or
    /// two each.
    public let limit: Int

    public init(suggester: any FolderSuggester, limit: Int = 25) {
        self.suggester = suggester
        self.limit = limit
    }

    public func suggest(root: URL, rules: [Rule], now: Date = Date()) async throws -> SuggestionResult {
        let resolvedRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        let plan = try DryRun.plan(root: resolvedRoot, rules: rules, now: now)
        let unmatched = plan.skipped.filter { $0.reason == .noMatchingRule }.map(\.url)
        let existing = try Self.existingFolders(in: resolvedRoot)

        var result = SuggestionResult()
        var claimed = Set<String>()
        for url in unmatched.prefix(limit) {
            guard let info = try? FileInfo.read(url), info.type == .regularFile, !info.isBusy,
                  info.snapshot != nil else { continue }
            let sample = FileSample(name: info.name, kind: FileKind(for: info), size: info.size,
                                    created: info.created, excerpt: ContentExtractor.excerpt(of: url))
            let proposal: FolderProposal
            do {
                proposal = try await suggester.propose(for: sample, existingFolders: existing)
            } catch {
                result.problems.append(SuggestionProblem(url: url, message: "The model couldn't suggest a folder: \(error)"))
                continue
            }
            do {
                let suggestion = try validate(proposal, for: info, root: resolvedRoot, existing: existing, claimed: claimed)
                claimed.insert(suggestion.destination.path)
                result.suggestions.append(suggestion)
            } catch {
                result.problems.append(SuggestionProblem(url: url, message: "Ignored an unusable suggestion: \(error)"))
            }
        }
        return result
    }

    private func validate(_ proposal: FolderProposal, for info: FileInfo, root: URL,
                          existing: [String], claimed: Set<String>) throws -> Suggestion {
        guard let snapshot = info.snapshot else { throw SuggestionEngineError.unverifiable }
        var name = try FolderName.validate(proposal.folder)
        let match = existing.first { $0.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        if let match { name = match }
        let folder = try PathConfinement.destination(root: root, folderName: name)
        guard let destination = Planner.freeName(info.name, in: folder, claimed: claimed,
                                                 itemExists: { FileManager.default.fileExists(atPath: $0.path) }) else {
            throw SuggestionEngineError.noFreeName
        }
        return Suggestion(id: UUID(), source: info.url, snapshot: snapshot, folderName: name, isNewFolder: match == nil,
                          destination: destination, confidence: proposal.confidence,
                          reason: String(proposal.reason.prefix(300)))
    }

    /// Real, visible folders directly inside the root; links and hidden
    /// folders are not offered to the model.
    static func existingFolders(in root: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.path)
            .filter { name in
                guard !name.hasPrefix(".") else { return false }
                var info = stat()
                return lstat(root.appendingPathComponent(name).path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
            }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

public enum SuggestionEngineError: Error, Sendable {
    case noFreeName
    case unverifiable
}
