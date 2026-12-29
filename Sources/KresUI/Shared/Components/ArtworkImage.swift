import RushCore
import SwiftUI

struct ArtworkImage: View {
    let url: URL?
    let cornerRadius: CGFloat
    let targetSize: CGFloat?

    @Environment(\.displayScale) private var displayScale
    @Environment(\.rushDataSaver) private var isDataSaver
    @State private var measuredPointSide: CGFloat?
    @State private var loadedImage: PlatformImage?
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

    /// YouTube's 4:3 previews have black bars above and below a 16:9 picture. This much larger, a square has none.
    nonisolated static func letterboxScale(url: URL?, imageSize: CGSize) -> CGFloat {
        guard url?.host() == "i.ytimg.com", imageSize.height > 0,
              abs(imageSize.width / imageSize.height - 4.0 / 3.0) < 0.02 else { return 1 }
        return 4.0 / 3.0
    }

    private var effectivePointSize: CGFloat? {
        targetSize ?? measuredPointSide
    }

    private var targetPixelSize: Int {
        let base = ImageCache.bucketPixelSize(for: effectivePointSize, scale: displayScale)
        return isDataSaver ? min(base, 256) : base
    }

    private var fetchURL: URL? {
        guard isDataSaver, let url else { return url }
        return ArtworkURLHelper.upgrade(url, size: 300) ?? url
    }

    private var currentKey: LoadKey {
        LoadKey(url: url, pixelSize: targetPixelSize)
    }

    var body: some View {
        let key = currentKey
        let fullCached = isDataSaver ? ImageCache.shared.cachedImage(for: url, maxPixelSize: ImageCache.bucketPixelSize(for: effectivePointSize, scale: displayScale)) : nil
        let exactCached = fullCached ?? ImageCache.shared.cachedImage(for: fetchURL, maxPixelSize: key.pixelSize)
        // Hold the previous loadedImage briefly while the next song's cover fetches to avoid placeholder flashes.
        let activeImage = exactCached
            ?? (loadedKey == key ? loadedImage : nil)
            ?? ImageCache.shared.cachedImage(for: url, maxPixelSize: key.pixelSize, allowAnyBucketFallback: true)
            ?? (url != nil ? loadedImage : nil)

        Group {
            if let activeImage {
                // Overlay keeps the proposed size, so wide (16:9) thumbnails crop instead of spilling out.
                Color.clear
                    .overlay {
                        Image(platformImage: activeImage)
                            .resizable().scaledToFill()
                            .scaleEffect(Self.letterboxScale(url: url, imageSize: activeImage.size))
                    }
            } else {
                ZStack {
                    Color.white.opacity(0.08)
                    Image(systemName: "music.note")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .modifier(OptionalSideMeasurementModifier(enabled: targetSize == nil, measuredSide: $measuredPointSide))
        .task(id: key) {
            guard let url else {
                if loadedImage != nil || loadedKey != key {
                    loadedImage = nil
                    loadedKey = key
                }
                return
            }
            if targetSize == nil && measuredPointSide == nil {
                await Task.yield()
                if Task.isCancelled { return }
            }
            // Skip state writes when the memory cache already satisfied the frame synchronously,
            // avoiding redundant view invalidations during scrolling.
            let targetURL = fetchURL ?? url
            if ImageCache.shared.cachedImage(for: url, maxPixelSize: ImageCache.bucketPixelSize(for: effectivePointSize, scale: displayScale)) != nil
                || ImageCache.shared.cachedImage(for: targetURL, maxPixelSize: key.pixelSize) != nil {
                return
            }
            // Brief fling debounce: cards scrolled past in a fast flick cancel before hitting
            // disk, network, or the image decoder.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            let fetched = await ImageCache.shared.image(for: targetURL, maxPixelSize: key.pixelSize)
            guard !Task.isCancelled else { return }
            loadedImage = fetched
            loadedKey = key
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

private struct OptionalSideMeasurementModifier: ViewModifier {
    let enabled: Bool
    @Binding var measuredSide: CGFloat?

    func body(content: Content) -> some View {
        if enabled {
            content.onGeometryChange(for: CGFloat.self) { proxy in
                max(proxy.size.width, proxy.size.height)
            } action: { newSide in
                guard newSide > 0 else { return }
                if abs((measuredSide ?? 0) - newSide) > 8 {
                    measuredSide = newSide
                }
            }
        } else {
            content
        }
    }
}
