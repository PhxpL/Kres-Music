import AppKit
import CoreTransferable
import RushCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum CardExport {
    static func image(of view: some View) -> CGImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.cgImage
    }

    static func png(_ image: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    static func copy(_ image: CGImage) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([NSImage(cgImage: image, size: .zero)])
    }

    /// Asks where to save. Nil when the person cancels.
    static func askWhere(name: String, type: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// Draws the chosen lines as they are sung. There is no sound in it: people add the song
    /// where they post, from that app's own licensed library.
    static func writeClip(
        to url: URL,
        card: LyricCard,
        clip: ClosedRange<TimeInterval>,
        progress: @MainActor (Double) -> Void
    ) async throws {
        let framesPerSecond: Int32 = 30
        // Written aside, so a failed or cancelled clip never replaces a file that was there.
        let draft = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: draft) }

        let writer = try SilentVideoWriter(url: draft, size: card.size, framesPerSecond: framesPerSecond)
        let frames = Int(((clip.upperBound - clip.lowerBound) * Double(framesPerSecond)).rounded())
        let renderer = ImageRenderer(content: card)
        renderer.isOpaque = true
        do {
            for frame in 0..<frames {
                try Task.checkCancellation()
                var moment = card
                moment.currentMs = Int((clip.lowerBound + Double(frame) / Double(framesPerSecond)) * 1000)
                renderer.content = moment
                try await writer.append { context in
                    renderer.render { _, draw in draw(context) }
                }
                if frame % 5 == 0 {
                    progress(Double(frame) / Double(frames))
                    await Task.yield()
                }
            }
            try await writer.finish()
        } catch {
            writer.cancel()
            throw error
        }
        if FileManager.default.fileExists(atPath: url.path) {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: draft)
        } else {
            try FileManager.default.moveItem(at: draft, to: url)
        }
    }
}

/// Only drawn at full size when something actually takes it.
struct SharedCard: Transferable {
    let name: String
    let render: @MainActor @Sendable () -> CGImage?

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { card in
            guard let data = await MainActor.run(body: { card.render().flatMap(CardExport.png) }) else {
                throw CocoaError(.fileWriteUnknown)
            }
            return data
        }
        .suggestedFileName { $0.name + ".png" }
    }
}

struct CardButtons: View {
    let name: String
    let render: @MainActor @Sendable () -> CGImage?
    @State private var didCopy = false

    var body: some View {
        HStack(spacing: 8) {
            Button(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc") {
                guard let image = render() else { return }
                CardExport.copy(image)
                didCopy = true
            }
            Button("Save Image…", systemImage: "square.and.arrow.down") {
                guard let url = CardExport.askWhere(name: name, type: .png),
                      let data = render().flatMap(CardExport.png) else { return }
                do {
                    try data.write(to: url, options: .atomic)
                } catch {
                    NSAlert(error: error).runModal()
                }
            }
            ShareLink(item: SharedCard(name: name, render: render), preview: SharePreview(name)) {
                Label("Share…", systemImage: "square.and.arrow.up")
            }
        }
        .task(id: didCopy) {
            guard didCopy else { return }
            try? await Task.sleep(for: .seconds(2))
            didCopy = false
        }
    }
}

/// Shows something drawn at export size, scaled down to fit.
struct CardPreview<Content: View>: View {
    let size: CGSize
    let fitting: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        let scale = min(fitting.width / size.width, fitting.height / size.height)
        content
            .scaleEffect(scale)
            .frame(width: size.width * scale, height: size.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
            .frame(width: fitting.width, height: fitting.height)
    }
}
