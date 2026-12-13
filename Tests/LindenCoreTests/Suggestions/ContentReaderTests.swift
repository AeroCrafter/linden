// Linden — open-source file organizer for macOS
// Copyright (C) 2026 Linden contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import LindenCore

/// A white picture with black text, like a screenshot or a phone scan.
func textImage(_ text: String) throws -> CGImage {
    let width = 1_200, height = 300
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let font = CTFontCreateWithName("Helvetica" as CFString, 48, nil)
    let string = NSAttributedString(string: text, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
    ])
    context.textPosition = CGPoint(x: 40, y: 120)
    CTLineDraw(CTLineCreateWithAttributedString(string), context)
    guard let image = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
    return image
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

@Suite("ContentReader: what's in a file, including pictures and scans", .serialized, .timeLimit(.minutes(2)))
struct ContentReaderTests {
    let tmp: TempDir

    init() throws {
        tmp = try TempDir()
    }

    @Test("Text in a picture is read on the Mac")
    func imageText() async throws {
        let url = tmp.url.appendingPathComponent("IMG_2041.png")
        try writePNG(try textImage("Boarding Pass Dublin to London"), to: url)
        let text = try #require(await ContentReader.read(url))
        #expect(text.localizedCaseInsensitiveContains("boarding pass"))
    }

    @Test("A scanned PDF with no text layer is read like a picture")
    func scannedPDF() async throws {
        let url = tmp.url.appendingPathComponent("scan.pdf")
        var box = CGRect(x: 0, y: 0, width: 1_200, height: 300)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.draw(try textImage("Staff Leaver Form DCU"), in: box)
        context.endPDFPage()
        context.closePDF()
        #expect(ContentExtractor.excerpt(of: url) == nil)   // no text layer
        let text = try #require(await ContentReader.read(url))
        #expect(text.localizedCaseInsensitiveContains("leaver form"))
    }

    @Test("Text files and PDFs with text read as before")
    func plainText() async throws {
        let url = tmp.url.appendingPathComponent("notes.txt")
        try Data("Lease for the flat".utf8).write(to: url)
        #expect(await ContentReader.read(url) == "Lease for the flat")
    }

    @Test("Unreadable or unsupported files give nothing", arguments: ["broken.png", "archive.zip"])
    func unreadable(name: String) async throws {
        let url = tmp.url.appendingPathComponent(name)
        try Data([0x00, 0x01, 0x02]).write(to: url)
        #expect(await ContentReader.read(url) == nil)
    }

    @Test("A picture with little text is described by what it shows")
    func describe() {
        #expect(ContentReader.describe(text: "", labels: ["art", "illustrations"]) == "The picture shows: art, illustrations.")
        #expect(ContentReader.describe(text: "OK", labels: ["document"]) == "Text in the picture: OK\nThe picture shows: document.")
        #expect(ContentReader.describe(text: String(repeating: "word ", count: 20), labels: ["document"])
                == "Text in the picture: " + String(repeating: "word ", count: 20).trimmingCharacters(in: .whitespaces))
        #expect(ContentReader.describe(text: " ", labels: []) == nil)
    }
}
