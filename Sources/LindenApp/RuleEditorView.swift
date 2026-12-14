// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import LindenCore
import SwiftUI

struct RuleEditorView: View {
    @State var draft: RuleDraft
    let onSave: (Rule) -> Void
    let onCancel: () -> Void
    @State private var choosingFolder = false

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $draft.name, prompt: Text("Invoices"))
                    Toggle("Rule is on", isOn: $draft.isEnabled)
                }

                Section("If") {
                    Picker("Match", selection: $draft.match) {
                        Text("all of these are true").tag(MatchMode.all)
                        Text("any of these is true").tag(MatchMode.any)
                    }
                    ForEach($draft.conditions) { $condition in
                        ConditionRow(condition: $condition) {
                            draft.conditions.removeAll { $0.id == condition.id }
                        }
                    }
                    Button("Add Condition", systemImage: "plus") { draft.conditions.append(ConditionDraft()) }
                        .buttonStyle(.borderless)
                }

                Section("Then") {
                    Picker("Action", selection: $draft.actionKind) {
                        ForEach(RuleDraft.ActionKind.allCases) { Text($0.title).tag($0) }
                    }
                    action
                }

                if !draft.problems.isEmpty {
                    Section {
                        ForEach(draft.problems, id: \.self) { problem in
                            Label(problem, systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                        }
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Save Rule") {
                    if let rule = try? draft.makeRule() { onSave(rule) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.problems.isEmpty)
            }
            .padding()
        }
        .frame(minWidth: 600, minHeight: 560)
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { draft.folderPath = (url.path as NSString).abbreviatingWithTildeInPath }
        }
    }

    @ViewBuilder
    private var action: some View {
        switch draft.actionKind {
        case .moveToSubfolder:
            TextField("Folder", text: $draft.template, prompt: Text("Invoices/{year}"))
            tokenHelp
        case .moveToFolder:
            HStack {
                TextField("Destination", text: $draft.folderPath, prompt: Text("~/Documents/Archive"))
                Button("Choose…") { choosingFolder = true }
            }
            TextField("Subfolder (optional)", text: $draft.template, prompt: Text("{year}/{month}"))
            tokenHelp
        case .trash:
            Text("Files go to the Trash and are never deleted permanently. Each one can be put back from Activity.")
                .foregroundStyle(.secondary)
        }
    }

    private var tokenHelp: some View {
        Text("Use / for subfolders. Tokens: {year} {month} {day} {quarter} from the file's creation date, "
             + "{ext} for its extension, {kind} for its kind (e.g. PDFs).")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

struct ConditionRow: View {
    @Binding var condition: ConditionDraft
    let onRemove: () -> Void

    private var prompt: String {
        switch condition.field {
        case .extensionIs: "pdf, jpg"
        case .downloadedFrom: "dcu.ie"
        default: "invoice"
        }
    }

    var body: some View {
        HStack {
            Picker("Condition", selection: $condition.field) {
                ForEach(ConditionDraft.Field.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .frame(maxWidth: 260)

            switch condition.field.input {
            case .text:
                TextField("Value", text: $condition.text, prompt: Text(prompt))
                    .labelsHidden()
            case .number:
                TextField("Value", value: $condition.number, format: .number)
                    .labelsHidden()
                    .frame(maxWidth: 100)
                Spacer()
            case .kind:
                Picker("Kind", selection: $condition.kind) {
                    ForEach(FileKind.allCases, id: \.self) { Text($0.folderName).tag($0) }
                }
                .labelsHidden()
            }

            Button("Remove Condition", systemImage: "minus.circle", action: onRemove)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
    }
}
