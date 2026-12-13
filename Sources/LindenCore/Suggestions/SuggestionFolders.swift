// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

/// What `SuggestionEngine` knows about the folders and files in a watched folder.
extension SuggestionEngine {
    /// Files no rule matched that are safe to suggest for: regular, finished, verifiable.
    static func unmatchedFiles(root: URL, rules: [Rule], now: Date) throws -> [FileInfo] {
        try DryRun.plan(root: root, rules: rules, now: now).skipped
            .filter { $0.reason == .noMatchingRule }
            .compactMap { skip -> FileInfo? in
                guard let info = try? FileInfo.read(skip.url), info.type == .regularFile, !info.isBusy, info.snapshot != nil
                else { return nil }
                return info
            }
    }

    /// Most files read per folder for download sites; enough to see a pattern.
    static let siteSampleLimit = 200

    /// Real, visible folders directly inside the root, each with up to six
    /// visible names from inside it and where its files were downloaded
    /// from. Links and hidden folders aren't offered.
    static func existingFolders(in root: URL) throws -> [FolderProfile] {
        try visibleNames(in: root)
            .filter { name in
                var info = stat()
                return lstat(root.appendingPathComponent(name).path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
            }
            .map { name in
                let folder = root.appendingPathComponent(name)
                let names = (try? visibleNames(in: folder)) ?? []
                var sites: [String: Int] = [:]
                for file in names.prefix(siteSampleLimit) {
                    if let site = DownloadSource.site(of: folder.appendingPathComponent(file)) { sites[site, default: 0] += 1 }
                }
                return FolderProfile(name: name, sampleNames: Array(names.prefix(6)), sites: sites)
            }
    }

    private static func visibleNames(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// The folder holding most files from `site`: at least two, and at least
    /// 80% of all files from that site. A site spread across folders (a mail
    /// or file-sharing service) says nothing about the topic.
    static func siteVote(_ site: String, among profiles: [FolderProfile]) -> FolderProfile? {
        let counts = profiles.compactMap { profile in profile.sites[site].map { (profile, $0) } }
        let total = counts.reduce(0) { $0 + $1.1 }
        guard let best = counts.max(by: { $0.1 < $1.1 }), best.1 >= 2, Double(best.1) >= 0.8 * Double(total) else { return nil }
        return best.0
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

    /// Folders on disk, plus new folders suggested earlier (this run or a
    /// remembered one), so similar files are offered the same new folder.
    struct RunFolders {
        var profiles: [FolderProfile]
        var proposedNew: Set<String>

        /// A folder proposed earlier is still new, so at most medium.
        func adjust(_ decision: Decision) -> Decision {
            guard proposedNew.contains(decision.folderName) else { return decision }
            return Decision(folderName: decision.folderName, isNew: true, confidence: min(decision.confidence, .medium),
                            reason: decision.reason, fresh: decision.fresh)
        }

        mutating func remember(_ decision: Decision, files names: [String]) {
            guard decision.isNew else { return }
            if let index = profiles.firstIndex(where: { $0.name == decision.folderName }) {
                guard proposedNew.contains(decision.folderName) else { return }
                let merged = profiles[index].sampleNames + names.filter { !profiles[index].sampleNames.contains($0) }
                profiles[index] = FolderProfile(name: decision.folderName, sampleNames: Array(merged.prefix(6)))
            } else {
                profiles.append(FolderProfile(name: decision.folderName, sampleNames: Array(names.prefix(6))))
                proposedNew.insert(decision.folderName)
            }
        }
    }
}
