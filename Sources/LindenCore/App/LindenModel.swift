// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

/// Calls back into the main actor when the watcher finishes a run.
@MainActor
final class ReportRelay {
    var handler: () -> Void = {}
}

/// Everything the app window shows and does. Lives on the main actor; file
/// changes run on the automation queue (`AutomationService.perform`), so the
/// window, Run Now, Undo, and the watcher never race each other.
@MainActor
@Observable
public final class LindenModel {
    public private(set) var folders: [WatchedFolder] = []
    public private(set) var activity: [HistoryEntry] = []
    public private(set) var isWatching = false
    /// Set when the saved config couldn't be read. Saving is then refused, so
    /// the damaged file stays available for recovery.
    public private(set) var configError: String?
    /// The latest problem to show the user; the view clears it.
    public var lastError: String?
    /// Why AI suggestions can't be made on this Mac, if they can't.
    public let suggestionsUnavailableReason: String?
    public private(set) var isFindingSuggestions = false
    private var suggestionResults: [WatchedFolder.ID: SuggestionResult] = [:]

    @ObservationIgnored private let config: ConfigStore
    @ObservationIgnored private let history: HistoryStore
    @ObservationIgnored private let service: AutomationService
    @ObservationIgnored private let suggester: (any FolderSuggester)?

    public init(config: ConfigStore, history: HistoryStore, service: AutomationService,
                suggester: (any FolderSuggester)? = nil, suggesterUnavailableReason: String? = nil) {
        self.config = config
        self.history = history
        self.service = service
        self.suggester = suggester
        suggestionsUnavailableReason = suggester == nil
            ? (suggesterUnavailableReason ?? "AI suggestions aren't available.") : nil
        do {
            folders = try config.load()
        } catch {
            configError = "Linden couldn't read its settings at \(config.url.path) (\(error)). "
                + "Changes won't be saved until the file is fixed or removed."
        }
        service.setFolders(folders)
        refreshActivity()
    }

    /// Where settings and history live: ~/Library/Application Support/Linden,
    /// or $LINDEN_DATA_DIR when set (for development and trying things out
    /// without touching real settings).
    nonisolated public static func dataDirectory() throws -> URL {
        if let custom = ProcessInfo.processInfo.environment["LINDEN_DATA_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath, isDirectory: true)
        }
        return try HistoryStore.defaultURL().deletingLastPathComponent()
    }

    /// The real app: settings and history in `dataDirectory()`.
    public static func live() throws -> LindenModel {
        let directory = try dataDirectory()
        let history = try HistoryStore(url: directory.appendingPathComponent("history.sqlite"))
        let relay = ReportRelay()
        let service = AutomationService(runner: PlanRunner(history: history)) { _ in
            Task { @MainActor in relay.handler() }
        }
        let suggester: (any FolderSuggester)?
        let unavailableReason: String?
        switch AppleIntelligenceSuggester.availability {
        case .available:
            suggester = AppleIntelligenceSuggester()
            unavailableReason = nil
        case .unavailable(let reason):
            suggester = nil
            unavailableReason = reason
        }
        let model = LindenModel(config: ConfigStore(url: directory.appendingPathComponent("config.json")),
                                history: history, service: service,
                                suggester: suggester, suggesterUnavailableReason: unavailableReason)
        relay.handler = { [weak model] in model?.refreshActivity() }
        return model
    }

    // MARK: - Watching

    public func startWatching() {
        service.start()
        isWatching = true
    }

    public func stopWatching() {
        service.stop()
        isWatching = false
    }

    // MARK: - Folders and rules

    @discardableResult
    public func addFolder(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            lastError = "\(url.lastPathComponent) is not a folder."
            return false
        }
        let path = FolderAutomation.canonicalPath(url)
        guard !folders.contains(where: { FolderAutomation.canonicalPath($0.url) == path }) else {
            lastError = "Linden is already watching \(url.lastPathComponent)."
            return false
        }
        return commit(folders + [WatchedFolder(url: url.standardizedFileURL, rules: [])])
    }

    public func removeFolder(_ id: WatchedFolder.ID) {
        commit(folders.filter { $0.id != id })
    }

    public func setEnabled(_ enabled: Bool, for id: WatchedFolder.ID) {
        update(id) { $0.isEnabled = enabled }
    }

    /// Adds the rule, or replaces the rule with the same id.
    public func saveRule(_ rule: Rule, in folderID: WatchedFolder.ID) {
        update(folderID) { folder in
            if let index = folder.rules.firstIndex(where: { $0.id == rule.id }) {
                folder.rules[index] = rule
            } else {
                folder.rules.append(rule)
            }
        }
    }

    public func deleteRule(_ ruleID: Rule.ID, in folderID: WatchedFolder.ID) {
        update(folderID) { $0.rules.removeAll { $0.id == ruleID } }
    }

    /// Moves the rule at `source` so it ends up at index `destination`.
    public func moveRule(in folderID: WatchedFolder.ID, from source: Int, to destination: Int) {
        update(folderID) { folder in
            guard folder.rules.indices.contains(source), folder.rules.indices.contains(destination) else { return }
            folder.rules.insert(folder.rules.remove(at: source), at: destination)
        }
    }

    private func update(_ id: WatchedFolder.ID, _ change: (inout WatchedFolder) -> Void) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        var updated = folders
        change(&updated[index])
        commit(updated)
    }

    @discardableResult
    private func commit(_ newFolders: [WatchedFolder]) -> Bool {
        if let configError {
            lastError = configError
            return false
        }
        do {
            try config.save(newFolders)
        } catch {
            lastError = "Couldn't save settings: \(error.localizedDescription)"
            return false
        }
        folders = newFolders
        service.setFolders(newFolders)
        return true
    }

    // MARK: - Preview, Run Now, Activity, Undo

    public func preview(_ folderID: WatchedFolder.ID) throws -> Plan {
        guard let folder = folders.first(where: { $0.id == folderID }) else { return Plan() }
        return try DryRun.plan(root: folder.url, rules: folder.rules)
    }

    public func runNow(_ folderID: WatchedFolder.ID) async -> RunReport? {
        let plan: Plan
        do {
            plan = try preview(folderID)
        } catch {
            lastError = "Couldn't read the folder: \(error.localizedDescription)"
            return nil
        }
        let report = await service.perform { runner in runner.execute(plan) }
        refreshActivity()
        return report
    }

    /// Nil on success, otherwise why Undo was refused.
    public func undo(_ entryID: HistoryEntry.ID) async -> UndoError? {
        let result: Result<Void, UndoError> = await service.perform { runner in
            Result { () throws(UndoError) in try runner.undo(entryID) }
        }
        refreshActivity()
        if case .failure(let error) = result { return error }
        return nil
    }

    // MARK: - AI suggestions

    public func suggestions(for folderID: WatchedFolder.ID) -> [Suggestion] {
        suggestionResults[folderID]?.suggestions ?? []
    }

    public func suggestionProblems(for folderID: WatchedFolder.ID) -> [SuggestionProblem] {
        suggestionResults[folderID]?.problems ?? []
    }

    /// Asks the on-device model about files no rule matches. Moves nothing.
    public func findSuggestions(in folderID: WatchedFolder.ID) async {
        guard let suggester, let folder = folders.first(where: { $0.id == folderID }) else { return }
        isFindingSuggestions = true
        defer { isFindingSuggestions = false }
        do {
            suggestionResults[folderID] = try await SuggestionEngine(suggester: suggester)
                .suggest(root: folder.url, rules: folder.rules)
        } catch {
            lastError = "Couldn't look for suggestions: \(error.localizedDescription)"
        }
    }

    /// Moves the approved files through the normal runner (every safety
    /// check, history, Undo) and clears them from the list.
    public func approve(_ suggestionIDs: [Suggestion.ID], in folderID: WatchedFolder.ID) async {
        guard let folder = folders.first(where: { $0.id == folderID }) else { return }
        let ids = Set(suggestionIDs)
        let steps = suggestions(for: folderID).filter { ids.contains($0.id) }.map { $0.plannedStep(root: folder.url) }
        guard !steps.isEmpty else { return }
        let report = await service.perform { runner in runner.execute(Plan(steps: steps)) }
        suggestionResults[folderID]?.suggestions.removeAll { ids.contains($0.id) }
        refreshActivity()
        if !report.failures.isEmpty {
            lastError = report.failures
                .map { "\($0.source.lastPathComponent): \($0.reason.explanation)" }
                .joined(separator: "\n")
        }
    }

    public func dismiss(_ suggestionID: Suggestion.ID, in folderID: WatchedFolder.ID) {
        suggestionResults[folderID]?.suggestions.removeAll { $0.id == suggestionID }
    }

    public func refreshActivity() {
        do {
            activity = try history.entries(limit: 500)
        } catch {
            lastError = "Couldn't read history: \(error)"
        }
    }
}
