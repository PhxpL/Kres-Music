import AppKit
import Foundation
import ImageIO
import MediaPlayer

@MainActor
public final class NowPlayingBridge {
    public static let shared = NowPlayingBridge()

    private var artworkCache: [URL: MPMediaItemArtwork] = [:]
    private var artworkCacheOrder: [URL] = []
    private let maxCachedArtworks = 32
    private var inFlightArtworkURLs: Set<URL> = []
    private var activeTrackId: String?
    private var lastPlaybackState: MPNowPlayingPlaybackState = .unknown
    private var configured = false

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpMaximumConnectionsPerHost = 4
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()

    public func configure(
        onPlay: @escaping @MainActor () -> Void,
        onPause: @escaping @MainActor () -> Void,
        onTogglePlayPause: @escaping @MainActor () -> Void,
        onNext: @escaping @MainActor () -> Void,
        onPrevious: @escaping @MainActor () -> Void,
        onSeek: @escaping @MainActor (TimeInterval) -> Void
    ) {
        guard !configured else { return }
        configured = true

        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.playCommand.addTarget { _ in
            Task { @MainActor in onPlay() }
            return .success
        }
        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { _ in
            Task { @MainActor in onPause() }
            return .success
        }
        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { _ in
            Task { @MainActor in onTogglePlayPause() }
            return .success
        }
        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { _ in
            Task { @MainActor in onNext() }
            return .success
        }
        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { _ in
            Task { @MainActor in onPrevious() }
            return .success
        }
        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let pos = posEvent.positionTime
            Task { @MainActor in onSeek(pos) }
            return .success
        }
    }

    public func update(track: Track?, isPlaying: Bool, position: TimeInterval, duration: TimeInterval) {
        let infoCenter = MPNowPlayingInfoCenter.default()
        guard let track else {
            activeTrackId = nil
            infoCenter.nowPlayingInfo = nil
            if lastPlaybackState != .stopped {
                lastPlaybackState = .stopped
                infoCenter.playbackState = .stopped
            }
            return
        }

        activeTrackId = track.id

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artistDisplay,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let album = track.album?.name {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        if let artURL = track.highResArtworkURL, let cached = artworkCache[artURL] {
            info[MPMediaItemPropertyArtwork] = cached
        }
        infoCenter.nowPlayingInfo = info

        let nextState: MPNowPlayingPlaybackState = isPlaying ? .playing : .paused
        if lastPlaybackState != nextState {
            lastPlaybackState = nextState
            infoCenter.playbackState = nextState
        }

        if let artURL = track.highResArtworkURL,
           artworkCache[artURL] == nil,
           !inFlightArtworkURLs.contains(artURL) {
            inFlightArtworkURLs.insert(artURL)
            let expectedTrackId = track.id
            let session = self.session
            Task.detached(priority: .utility) {
                let image = await Self.fetchDownsampledArtwork(url: artURL, session: session)
                let artwork = image.map { Self.makeArtwork(from: $0) }
                await MainActor.run {
                    self.inFlightArtworkURLs.remove(artURL)
                    guard let artwork else { return }
                    self.storeArtwork(artwork, for: artURL)
                    guard self.activeTrackId == expectedTrackId else { return }
                    var current = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                    current[MPMediaItemPropertyArtwork] = artwork
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = current
                }
            }
        }
    }

    private nonisolated static func makeArtwork(from image: NSImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    private func storeArtwork(_ artwork: MPMediaItemArtwork, for url: URL) {
        if artworkCache[url] == nil {
            artworkCacheOrder.append(url)
        }
        artworkCache[url] = artwork
        while artworkCacheOrder.count > maxCachedArtworks {
            let evicted = artworkCacheOrder.removeFirst()
            artworkCache.removeValue(forKey: evicted)
        }
    }

    private nonisolated static func fetchDownsampledArtwork(url: URL, session: URLSession) async -> NSImage? {
        var request = URLRequest(url: url)
        request.cachePolicy = .returnCacheDataElseLoad
        guard let (data, _) = try? await session.data(for: request), !data.isEmpty else {
            return nil
        }
        let sourceOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOpts as CFDictionary) else {
            return NSImage(data: data)
        }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 512
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) else {
            return NSImage(data: data)
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
