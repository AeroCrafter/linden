// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// What sort of document a file is, picked from a fixed list so that the
/// same kind always gets the same label (a small model calls one CV "CV",
/// the next "Resume", the next "Professional profile").
public enum DocumentKind: String, CaseIterable, Sendable {
    case resume = "CV or resume"
    case coverLetter = "cover letter"
    case invoice = "invoice or receipt"
    case payslip = "payslip"
    case bankStatement = "bank statement"
    case taxDocument = "tax document"
    case ticket = "ticket, boarding pass or booking"
    case certificate = "certificate"
    case contract = "contract or agreement"
    case form = "form"
    case letter = "letter"
    case lectureMaterial = "lecture or course material"
    case coursework = "assignment or coursework"
    case researchPaper = "research paper or article"
    case book = "book or book chapter"
    case presentation = "presentation"
    case data = "spreadsheet or data"
    case code = "code or software"
    case photo = "photo"
    case screenshot = "screenshot"
    case artwork = "artwork or illustration"
    case other = "something else"

    /// Personal records whose topic is the kind itself, so they belong
    /// together whatever they say (one CV is about data, the next about
    /// security). For course material or photos the topic decides instead.
    public var keepsTogether: Bool {
        switch self {
        case .resume, .coverLetter, .invoice, .payslip, .bankStatement, .taxDocument, .ticket, .certificate: true
        default: false
        }
    }
}
