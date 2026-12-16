import SwiftUI

struct ArtworkImage: View {
    let url: URL?
    let cornerRadius: CGFloat
    let targetSize: CGFloat?

    @Environment(\.displayScale) private var displayScale
    @State private var measuredPointSide: CGFloat?
    @State private var loadedImage: NSImage?
    @State private var loadedKey: LoadKey?

    private struct LoadKey: Equatable {
        let url: URL?
        let pixelSize: Int
    }

    init(url: URL?, cornerRadius: CGFloat = 10, targetSize: CGFloat? = nil) {
        self.url = url
        self.cornerRadius = cornerRadius
        self.targetSize = targetSize
    }

    private var effectivePointSize: CGFloat? {
        targetSize ?? measuredPointSide
    }

    private var targetPixelSize: Int {
        ImageCache.bucketPixelSize(for: effectivePointSize, scale: displayScale)
    }

    private var currentKey: LoadKey {
        LoadKey(url: url, pixelSize: targetPixelSize)
    }

    var body: some View {
        let key = currentKey
        let hasExactSize = targetSize != nil || measuredPointSide != nil
        let cached = ImageCache.shared.cachedImage(
            for: url,
            maxPixelSize: key.pixelSize,
            allowAnyBucketFallback: !hasExactSize
        )
        let activeImage = cached ?? (loadedKey == key ? loadedImage : nil)

        Group {
            if let activeImage {
                Image(nsImage: activeImage)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.white.opacity(0.08)
                    Image(systemName: "music.note")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            max(proxy.size.width, proxy.size.height)
        } action: { newSide in
            guard targetSize == nil, newSide > 0 else { return }
            if abs((measuredPointSide ?? 0) - newSide) > 8 {
                measuredPointSide = newSide
            }
        }
        .task(id: key) {
            guard let url else {
                loadedImage = nil
                loadedKey = key
                return
            }
            if targetSize == nil && measuredPointSide == nil {
                await Task.yield()
                if Task.isCancelled { return }
            }
            if let syncHit = ImageCache.shared.cachedImage(for: url, maxPixelSize: key.pixelSize) {
                loadedImage = syncHit
                loadedKey = key
                return
            }
            let fetched = await ImageCache.shared.image(for: url, maxPixelSize: key.pixelSize)
            guard !Task.isCancelled else { return }
            loadedImage = fetched
            loadedKey = key
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

func formatDuration(_ seconds: TimeInterval?) -> String {
    guard let seconds, seconds.isFinite, seconds > 0 else { return "0:00" }
    let total = Int(seconds.rounded())
    let m = total / 60
    let s = total % 60
    return String(format: "%d:%02d", m, s)
}
