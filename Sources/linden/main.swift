// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import LindenCore

// Command-line companion to the app.
//   linden dry-run ~/Downloads rules.json   show what the rules would do (changes nothing)
//   linden check-name ~/Downloads "Tax 2026" check a folder name against Linden's safety rules

let arguments = Array(CommandLine.arguments.dropFirst())

func usage() -> Never {
    let text = """
    usage:
      linden dry-run <folder> <rules.json>
      linden check-name <root-folder> <folder-name>

    """
    FileHandle.standardError.write(Data(text.utf8))
    exit(64)  // EX_USAGE
}

func folderURL(_ path: String) -> URL {
    URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
}

func describe(_ reason: SkipReason) -> String {
    switch reason {
    case .busy: "still being written"
    case .symbolicLink: "symbolic link"
    case .notARegularFile: "not a regular file"
    case .noMatchingRule: "no matching rule"
    case .alreadyInPlace: "already in place"
    case .invalidDestination(let detail): "invalid destination: \(detail)"
    }
}

func dryRun(folder: String, rulesPath: String) {
    let root = folderURL(folder)
    do {
        let data = try Data(contentsOf: URL(fileURLWithPath: (rulesPath as NSString).expandingTildeInPath))
        let rules = try JSONDecoder().decode([Rule].self, from: data)
        let plan = try DryRun.plan(root: root, rules: rules)
        print("Dry run of \(root.resolvingSymlinksInPath().path) (nothing was changed)\n")
        for step in plan.steps {
            switch step.operation {
            case .move(let target):
                print("  move   \(step.source.lastPathComponent)  →  \(target.path)   [\(step.ruleName)]")
            case .trash:
                print("  trash  \(step.source.lastPathComponent)   [\(step.ruleName)]")
            }
        }
        for skip in plan.skipped where skip.reason != .noMatchingRule {
            print("  skip   \(skip.url.lastPathComponent)  (\(describe(skip.reason)))")
        }
        let unmatched = plan.skipped.filter { $0.reason == .noMatchingRule }.count
        print("\n\(plan.steps.count) planned, \(plan.skipped.count - unmatched) skipped, \(unmatched) not matched by any rule")
    } catch {
        FileHandle.standardError.write(Data("error: \(error)\n".utf8))
        exit(1)
    }
}

switch arguments.first {
case "dry-run" where arguments.count == 3:
    dryRun(folder: arguments[1], rulesPath: arguments[2])
case "check-name" where arguments.count == 3:
    do {
        let destination = try PathConfinement.destination(root: folderURL(arguments[1]), folderName: arguments[2])
        print("ok: \(destination.path)")
    } catch {
        print("refused: \(error)")
        exit(1)
    }
default:
    usage()
}
