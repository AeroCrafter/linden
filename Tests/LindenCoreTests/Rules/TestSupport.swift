// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
@testable import LindenCore

/// 2026-03-14 10:00:00 UTC — a fixed "now" so date tests never depend on the clock.
let fixedNow = Date(timeIntervalSince1970: 1_773_482_400)

var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}

func daysAgo(_ days: Double) -> Date { fixedNow.addingTimeInterval(-days * 86_400) }

/// A FileInfo that doesn't exist on disk, for pure planner and condition tests.
func fakeFile(_ name: String,
              in directory: String = "/w",
              size: Int64 = 1_000,
              created: Date = fixedNow,
              modified: Date = fixedNow,
              type: FileInfo.EntryType = .regularFile,
              isBusy: Bool = false,
              downloadSite: String? = nil,
              added: Date? = nil,
              lastOpened: Date? = nil) -> FileInfo {
    FileInfo(url: URL(fileURLWithPath: directory).appendingPathComponent(name),
             type: type, size: size, created: created, modified: modified, isBusy: isBusy,
             downloadSite: downloadSite, added: added, lastOpened: lastOpened)
}
