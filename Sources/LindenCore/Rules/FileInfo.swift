// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UniformTypeIdentifiers

/// What Linden knows about one entry in a watched folder. Read once per scan,
/// so conditions never touch the file system themselves.
public struct FileInfo: Hashable, Sendable {
    public enum EntryType: Hashable, Sendable {
        case regularFile, directory, symbolicLink, other
    }

    public let url: URL
    public let type: EntryType
    public let size: Int64
    public let created: Date
    public let modified: Date
    /// Still being written (see `FileReadiness`).
    public let isBusy: Bool
    /// Identity and state on disk, for regular files read from disk.
    public let snapshot: FileSnapshot?
    /// The site the file was downloaded from, if the browser recorded one
    /// (see `DownloadSource`). Read with the rest of the entry, so conditions
    /// stay pure.
    public let downloadSite: String?
    /// When the file arrived in its folder, if the volume records it.
    public let added: Date?
    /// When the file was last opened, if the system knows.
    public let lastOpened: Date?

    public init(url: URL, type: EntryType, size: Int64, created: Date, modified: Date, isBusy: Bool,
                snapshot: FileSnapshot? = nil, downloadSite: String? = nil,
                added: Date? = nil, lastOpened: Date? = nil) {
        self.url = url
        self.type = type
        self.size = size
        self.created = created
        self.modified = modified
        self.isBusy = isBusy
        self.snapshot = snapshot
        self.downloadSite = downloadSite
        self.added = added
        self.lastOpened = lastOpened
    }

    /// Full file name, including the extension.
    public var name: String { url.lastPathComponent }
    /// The name without its extension.
    public var baseName: String { (name as NSString).deletingPathExtension }
    /// Lowercased extension, empty if none.
    public var fileExtension: String { (name as NSString).pathExtension.lowercased() }
    public var isHidden: Bool { name.hasPrefix(".") }

    /// Reads an entry without following symbolic links.
    public static func read(_ url: URL) throws -> FileInfo {
        let keys: Set<URLResourceKey> = [
            .isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey,
            .fileSizeKey, .creationDateKey, .contentModificationDateKey,
            .addedToDirectoryDateKey, .contentAccessDateKey,
        ]
        let values = try url.resourceValues(forKeys: keys)
        let type: EntryType
        if values.isSymbolicLink == true {
            type = .symbolicLink
        } else if values.isRegularFile == true {
            type = .regularFile
        } else if values.isDirectory == true {
            type = .directory
        } else {
            type = .other
        }
        let created = values.creationDate ?? .distantPast
        return FileInfo(
            url: url,
            type: type,
            size: Int64(values.fileSize ?? 0),
            created: created,
            modified: values.contentModificationDate ?? created,
            isBusy: type == .regularFile && FileReadiness.isBusy(url, created: created, size: values.fileSize ?? 0),
            snapshot: type == .regularFile ? FileSnapshot.take(url) : nil,
            downloadSite: type == .regularFile ? DownloadSource.site(of: url) : nil,
            added: values.addedToDirectoryDate,
            lastOpened: values.contentAccessDate
        )
    }
}

/// Broad file categories, derived from the system's Uniform Type Identifiers.
public enum FileKind: String, Codable, CaseIterable, Sendable {
    case image, video, audio, pdf, document, spreadsheet, presentation, archive, diskImage, application, other

    public init(for file: FileInfo) {
        guard let type = UTType(filenameExtension: file.fileExtension) else {
            self = .other
            return
        }
        // Order matters: a PDF or a spreadsheet is also "content", so check
        // the specific kinds before the general ones.
        let checks: [(UTType, FileKind)] = [
            (.pdf, .pdf),
            (.image, .image),
            (.movie, .video),
            (.audio, .audio),
            (.spreadsheet, .spreadsheet),
            (.presentation, .presentation),
            (.diskImage, .diskImage),
            (.archive, .archive),
            (.application, .application),
            (.applicationBundle, .application),
            (.text, .document),
            (.rtf, .document),
        ]
        if let match = checks.first(where: { type.conforms(to: $0.0) }) {
            self = match.1
        } else if Self.documentExtensions.contains(file.fileExtension) {
            self = .document
        } else {
            self = .other
        }
    }

    /// Word-processing formats that don't conform to a public text type.
    private static let documentExtensions: Set<String> = ["doc", "docx", "pages", "odt"]

    /// Human-readable plural, used by the `{kind}` template token.
    public var folderName: String {
        switch self {
        case .image: "Images"
        case .video: "Videos"
        case .audio: "Audio"
        case .pdf: "PDFs"
        case .document: "Documents"
        case .spreadsheet: "Spreadsheets"
        case .presentation: "Presentations"
        case .archive: "Archives"
        case .diskImage: "Disk Images"
        case .application: "Applications"
        case .other: "Other"
        }
    }
}
