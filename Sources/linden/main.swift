// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import LindenCore

// Command-line companion. For now it only checks a folder name, which is
// handy for trying out the validation rules by hand:
//   linden check-name ~/Downloads "Tax 2026"

let arguments = Array(CommandLine.arguments.dropFirst())

func usage() -> Never {
    FileHandle.standardError.write(Data("usage: linden check-name <root-folder> <folder-name>\n".utf8))
    exit(64)  // EX_USAGE
}

guard arguments.first == "check-name", arguments.count == 3 else { usage() }

let root = URL(fileURLWithPath: (arguments[1] as NSString).expandingTildeInPath, isDirectory: true)
do {
    let destination = try PathConfinement.destination(root: root, folderName: arguments[2])
    print("ok: \(destination.path)")
} catch {
    print("refused: \(error)")
    exit(1)
}
