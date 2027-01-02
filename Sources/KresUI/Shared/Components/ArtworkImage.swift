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

    private func resolveRenderImage(
        key: LoadKey,
        resolvedFetchURL: URL?,
        basePixelSize: Int
    ) -> (image: PlatformImage?, exactMatch: Bool) {
        if loadedKey == key, let loadedImage {
            return (loadedImage, true)
        }
        if let cached = ImageCache.shared.cachedRenderImage(
            primaryURL: resolvedFetchURL,
            primaryPixelSize: key.pixelSize,
            alternateURL: isDataSaver ? url : nil,
            alternatePixelSize: isDataSaver ? basePixelSize : nil
        ) {
            return (cached.image, cached.isExact)
        }
        // Hold the previous loadedImage briefly while the next song's cover fetches to avoid placeholder flashes.
        return (url != nil ? loadedImage : nil, false)
    }

    var body: some View {
        let basePixelSize = ImageCache.bucketPixelSize(for: effectivePointSize, scale: displayScale)
        let targetPixelSize = isDataSaver ? min(basePixelSize, 256) : basePixelSize
        let key = LoadKey(url: url, pixelSize: targetPixelSize)
        let resolvedFetchURL: URL? = isDataSaver ? (ArtworkURLHelper.upgrade(url, size: 300) ?? url) : url
        let (activeImage, exactMatch) = resolveRenderImage(
            key: key,
            resolvedFetchURL: resolvedFetchURL,
            basePixelSize: basePixelSize
        )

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
            guard let targetURL = resolvedFetchURL else {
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
            if exactMatch {
                return
            }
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
