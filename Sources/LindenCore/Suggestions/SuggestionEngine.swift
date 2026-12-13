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
    /// Other files in the same series (see `SeriesGrouper`), decided together.
    public let relatedNames: [String]

    public init(name: String, kind: FileKind, size: Int64, created: Date, excerpt: String?, relatedNames: [String] = []) {
        self.name = name
        self.kind = kind
        self.size = size
        self.created = created
        self.excerpt = excerpt
        self.relatedNames = relatedNames
    }
}

/// An existing folder as the model sees it: its name and a few of the
/// names inside, so it can judge the folder's topic rather than guess from
/// the name alone.
public struct FolderProfile: Sendable, Equatable {
    public let name: String
    public let sampleNames: [String]

    public init(name: String, sampleNames: [String]) {
        self.name = name
        self.sampleNames = sampleNames
    }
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

/// The model's pick among existing folders.
public struct FolderChoice: Sendable, Equatable {
    /// Exactly one of the offered names, or nil for "none of these".
    public let folder: String?
    /// A few words on what the file is, used to explain the suggestion.
    public let fileIs: String

    public init(folder: String?, fileIs: String) {
        self.folder = folder
        self.fileIs = fileIs
    }
}

/// Anything that can suggest folders: Apple's on-device model in the app, a
/// scripted fake in tests. Linden asks in small steps a small model handles
/// well, and decides the confidence itself.
public protocol FolderSuggester: Sendable {
    /// Step 1, a forced choice: the best existing folder, or none.
    func chooseExisting(for file: FileSample, among folders: [FolderProfile]) async throws -> FolderChoice
    /// Step 2, yes or no: does the file belong with what's already in this
    /// folder? Nil if this suggester can't check.
    func confirm(_ file: FileSample, belongsIn folder: FolderProfile) async throws -> Bool?
    /// Step 3, only when no existing folder fits: a name for a new folder.
    func proposeNewFolder(for file: FileSample, existingFolders: [FolderProfile]) async throws -> FolderProposal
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
        let unmatched = try Self.unmatchedFiles(root: resolvedRoot, rules: rules, now: now)
        var folders = RunFolders(profiles: try Self.existingFolders(in: resolvedRoot))

        var result = SuggestionResult()
        var claimed = Set<String>()
        for group in SeriesGrouper.group(unmatched).prefix(limit) {
            let excerpts = group.map { ContentExtractor.excerpt(of: $0.url) }
            let lead = excerpts.firstIndex { $0 != nil } ?? 0
            let sample = FileSample(name: group[lead].name, kind: FileKind(for: group[lead]), size: group[lead].size,
                                    created: group[lead].created, excerpt: excerpts[lead],
                                    relatedNames: group.enumerated().filter { $0.offset != lead }.map(\.element.name))
            do {
                let decision = folders.adjust(try await decide(sample, profiles: folders.profiles))
                let folder = try PathConfinement.destination(root: resolvedRoot, folderName: decision.folderName)
                for info in group {
                    guard let snapshot = info.snapshot,
                          let destination = Planner.freeName(info.name, in: folder, claimed: claimed,
                                                             itemExists: { FileManager.default.fileExists(atPath: $0.path) })
                    else { throw SuggestionEngineError.noFreeName }
                    claimed.insert(destination.path)
                    result.suggestions.append(Suggestion(
                        id: UUID(), source: info.url, snapshot: snapshot, folderName: decision.folderName,
                        isNewFolder: decision.isNew, destination: destination,
                        confidence: decision.confidence, reason: decision.reason))
                }
                folders.remember(decision, files: group.map(\.name))
            } catch let error as ModelError {
                for info in group {
                    let message = "The model couldn't suggest a folder: \(error.underlying)"
                    result.problems.append(SuggestionProblem(url: info.url, message: message))
                }
            } catch {
                for info in group {
                    result.problems.append(SuggestionProblem(url: info.url, message: "Ignored an unusable suggestion: \(error)"))
                }
            }
        }
        return result
    }

    private struct ModelError: Error { let underlying: any Error }

    /// Files no rule matched that are safe to suggest for: regular, finished, verifiable.
    private static func unmatchedFiles(root: URL, rules: [Rule], now: Date) throws -> [FileInfo] {
        try DryRun.plan(root: root, rules: rules, now: now).skipped
            .filter { $0.reason == .noMatchingRule }
            .compactMap { skip -> FileInfo? in
                guard let info = try? FileInfo.read(skip.url), info.type == .regularFile, !info.isBusy, info.snapshot != nil
                else { return nil }
                return info
            }
    }

    /// Folders on disk, plus new folders suggested earlier in this run, so
    /// similar files are offered the same new folder.
    private struct RunFolders {
        var profiles: [FolderProfile]
        var proposedNew = Set<String>()

        /// A folder proposed earlier in this run is still new, so at most medium.
        func adjust(_ decision: Decision) -> Decision {
            guard proposedNew.contains(decision.folderName) else { return decision }
            return Decision(folderName: decision.folderName, isNew: true,
                            confidence: min(decision.confidence, .medium), reason: decision.reason)
        }

        mutating func remember(_ decision: Decision, files names: [String]) {
            guard decision.isNew else { return }
            if let index = profiles.firstIndex(where: { $0.name == decision.folderName }) {
                profiles[index] = FolderProfile(name: decision.folderName,
                                                sampleNames: Array((profiles[index].sampleNames + names).prefix(6)))
            } else {
                profiles.append(FolderProfile(name: decision.folderName, sampleNames: Array(names.prefix(6))))
                proposedNew.insert(decision.folderName)
            }
        }
    }

    private struct Decision {
        let folderName: String
        let isNew: Bool
        let confidence: SuggestionConfidence
        let reason: String
    }

    /// Asks the model in steps and works out Linden's own confidence; the
    /// model's self-rating is never more than an upper bound.
    /// - Existing folder picked and confirmed by the yes/no check: high.
    /// - Existing folder picked but this suggester can't check: medium.
    /// - Pick rejected by the check: ask for a new folder instead. If that
    ///   still lands on the rejected folder, low, and the reason says so.
    /// - New folder: at most medium, since nothing corroborates it.
    private func decide(_ sample: FileSample, profiles: [FolderProfile]) async throws -> Decision {
        var rejected: String?
        if !profiles.isEmpty {
            let choice = try await asking { try await suggester.chooseExisting(for: sample, among: profiles) }
            if let picked = choice.folder, let profile = profiles.first(where: { $0.name == picked }) {
                let reason = Self.sentence(choice.fileIs) + " Similar files are already in \(picked)."
                switch try? await suggester.confirm(sample, belongsIn: profile) {
                case true?: return Decision(folderName: picked, isNew: false, confidence: .high, reason: reason)
                case nil: return Decision(folderName: picked, isNew: false, confidence: .medium, reason: reason)
                case false?: rejected = picked
                }
            }
        }

        let proposal = try await asking { try await suggester.proposeNewFolder(for: sample, existingFolders: profiles) }
        var name = try FolderName.validate(proposal.folder)
        let names = profiles.map(\.name)
        let reason = String(proposal.reason.prefix(300))
        let existing = names.first { $0.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
            ?? Self.snap(name, to: names)
        guard let existing else {
            return Decision(folderName: name, isNew: true, confidence: min(proposal.confidence, .medium), reason: reason)
        }
        name = existing
        if name == rejected {
            return Decision(folderName: name, isNew: false, confidence: .low,
                            reason: "Linden's check doubts this folder fits. " + reason)
        }
        return Decision(folderName: name, isNew: false, confidence: min(proposal.confidence, .medium), reason: reason)
    }

    private func asking<T>(_ question: () async throws -> T) async throws -> T {
        do {
            return try await question()
        } catch {
            throw ModelError(underlying: error)
        }
    }

    private static func sentence(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard let first = trimmed.first else { return "" }
        return first.uppercased() + trimmed.dropFirst() + "."
    }

    /// The existing folder a proposed name is a near-duplicate of, such as
    /// "files_extraction_new" or "Files Extraction" for "files_extraction".
    static func snap(_ proposed: String, to existing: [String]) -> String? {
        func squash(_ text: String) -> String {
            text.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
        }
        let candidate = squash(proposed)
        return existing.first { name in
            let current = squash(name)
            guard min(current.count, candidate.count) >= 3 else { return current == candidate }
            if current == candidate { return true }
            let (short, long) = current.count < candidate.count ? (current, candidate) : (candidate, current)
            return long.hasPrefix(short) && long.count - short.count <= 4
        }
    }

    /// Real, visible folders directly inside the root, each with up to six
    /// visible names from inside it. Links and hidden folders aren't offered.
    static func existingFolders(in root: URL) throws -> [FolderProfile] {
        try visibleNames(in: root)
            .filter { name in
                var info = stat()
                return lstat(root.appendingPathComponent(name).path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
            }
            .map { name in
                FolderProfile(name: name, sampleNames: Array(((try? visibleNames(in: root.appendingPathComponent(name))) ?? []).prefix(6)))
            }
    }

    private static func visibleNames(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

public enum SuggestionEngineError: Error, Sendable {
    case noFreeName
    case unverifiable
}
