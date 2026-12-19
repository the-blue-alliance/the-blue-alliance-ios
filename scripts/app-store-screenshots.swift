import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Shot {
    let name: String
    let caption: String
}

struct Output {
    let prefix: String
    let source: String
    let size: CGSize
    let captionHeight: CGFloat
    let captionFontSize: CGFloat
    let screenshotWidth: CGFloat
    let cornerRadius: CGFloat
}

let shots = [
    Shot(name: "events", caption: "Every event, every season"),
    Shot(name: "matches", caption: "Match results as they're posted"),
    Shot(name: "breakdown", caption: "Full score breakdowns"),
    Shot(name: "match", caption: "Scores, video and start times"),
    Shot(name: "team-at-event", caption: "Follow a team through an event"),
    Shot(name: "rankings", caption: "Rankings and stats"),
    Shot(name: "team", caption: "Every team's season"),
    Shot(name: "district", caption: "District and regional points"),
    Shot(name: "mytba", caption: "Favorite teams and get notified"),
    Shot(name: "search", caption: "Find any team or event"),
]

let outputs = [
    Output(
        prefix: "iphone69",
        source: "iphone",
        size: CGSize(width: 1320, height: 2868),
        captionHeight: 0.17,
        captionFontSize: 0.07,
        screenshotWidth: 0.80,
        cornerRadius: 0.13
    ),
    Output(
        prefix: "iphone61",
        source: "iphone",
        size: CGSize(width: 1206, height: 2622),
        captionHeight: 0.17,
        captionFontSize: 0.07,
        screenshotWidth: 0.80,
        cornerRadius: 0.13
    ),
    Output(
        prefix: "ipad13",
        source: "ipad",
        size: CGSize(width: 2064, height: 2752),
        captionHeight: 0.15,
        captionFontSize: 0.052,
        screenshotWidth: 0.80,
        cornerRadius: 0.035
    ),
]

let background = CGColor(srgbRed: 0x1A / 255, green: 0x23 / 255, blue: 0x7E / 255, alpha: 1)
let bezel = CGColor(srgbRed: 0.05, green: 0.05, blue: 0.07, alpha: 1)

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func loadImage(_ url: URL) -> CGImage? {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
}

func render(_ shot: Shot, _ output: Output, screenshot: CGImage) -> CGImage {
    let width = Int(output.size.width)
    let height = Int(output.size.height)
    // No alpha channel: App Store Connect rejects images that have one.
    guard
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )
    else { fail("Couldn't create a \(width)x\(height) canvas") }

    let canvas = CGRect(origin: .zero, size: output.size)
    context.setFillColor(background)
    context.fill(canvas)

    let captionHeight = canvas.height * output.captionHeight
    let captionRect = CGRect(
        x: canvas.width * 0.07,
        y: canvas.height - captionHeight,
        width: canvas.width * 0.86,
        height: captionHeight
    )
    drawCaption(
        shot.caption,
        in: captionRect,
        fontSize: canvas.width * output.captionFontSize,
        context: context
    )

    let shotWidth = canvas.width * output.screenshotWidth
    let shotHeight = shotWidth * CGFloat(screenshot.height) / CGFloat(screenshot.width)
    let shotRect = CGRect(
        x: (canvas.width - shotWidth) / 2,
        y: canvas.height - captionHeight - shotHeight,
        width: shotWidth,
        height: shotHeight
    )
    let radius = shotWidth * output.cornerRadius
    let border = canvas.width * 0.012
    let frame = shotRect.insetBy(dx: -border, dy: -border)

    context.saveGState()
    context.setShadow(
        offset: CGSize(width: 0, height: -canvas.width * 0.01),
        blur: canvas.width * 0.04,
        color: CGColor(gray: 0, alpha: 0.45)
    )
    context.setFillColor(bezel)
    context.addPath(
        CGPath(
            roundedRect: frame,
            cornerWidth: radius + border,
            cornerHeight: radius + border,
            transform: nil
        )
    )
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(
        CGPath(roundedRect: shotRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    )
    context.clip()
    context.interpolationQuality = .high
    context.draw(screenshot, in: shotRect)
    context.restoreGState()

    guard let image = context.makeImage() else { fail("Couldn't render \(shot.name)") }
    return image
}

func drawCaption(_ caption: String, in rect: CGRect, fontSize: CGFloat, context: CGContext) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byWordWrapping
    let text = NSAttributedString(
        string: caption,
        attributes: [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .bold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph,
        ]
    )
    let bounds = text.boundingRect(
        with: CGSize(width: rect.width, height: rect.height),
        options: [.usesLineFragmentOrigin, .usesFontLeading]
    )
    let textRect = CGRect(
        x: rect.minX,
        y: rect.midY - bounds.height / 2,
        width: rect.width,
        height: bounds.height
    )

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    text.draw(with: textRect, options: [.usesLineFragmentOrigin, .usesFontLeading])
    NSGraphicsContext.restoreGraphicsState()
}

func write(_ image: CGImage, to url: URL) {
    guard
        let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        )
    else { fail("Couldn't write \(url.path)") }
    let options = [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary
    CGImageDestinationAddImage(destination, image, options)
    if !CGImageDestinationFinalize(destination) { fail("Couldn't write \(url.path)") }
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    fail("usage: app-store-screenshots <captures-folder> <output-folder>")
}
let captures = URL(fileURLWithPath: arguments[1])
let destination = URL(fileURLWithPath: arguments[2])
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

for (index, shot) in shots.enumerated() {
    let number = String(format: "%02d", index + 1)
    for output in outputs {
        let capture = captures.appendingPathComponent("\(output.source)-\(shot.name).png")
        guard let screenshot = loadImage(capture) else {
            print("skipped \(capture.lastPathComponent): not found")
            continue
        }
        let file = destination.appendingPathComponent("\(output.prefix)-\(number)-\(shot.name).jpg")
        write(render(shot, output, screenshot: screenshot), to: file)
        print("wrote \(file.lastPathComponent)")
    }
}
