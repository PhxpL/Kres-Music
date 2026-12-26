#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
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
    private var failedArtworkURL: URL?
    private var activeTrackId: String?
    private var lastPlaybackState: MPNowPlayingPlaybackState = .unknown
    private var lastReportedTrackId: String?
    private var lastReportedIsPlaying: Bool = false
    private var lastReportedRate: Float = 1.0
    private var lastReportedDuration: TimeInterval = 0
    private var lastReportedPosition: TimeInterval = 0
    private var lastReportedTimestamp: Date = .distantPast
    private var lastReportedHadArtwork: Bool = false
    private var configured = false

    private let session = ProxiedSession(configuration: {
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.httpMaximumConnectionsPerHost = 4
        config.timeoutIntervalForRequest = 15
        return config
    })

    // swiftlint:disable:next function_parameter_count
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

    public func update(
        track: Track?,
        isPlaying: Bool,
        position: TimeInterval,
        duration: TimeInterval,
        playbackRate: Float = 1.0
    ) {
        let infoCenter = MPNowPlayingInfoCenter.default()
        guard let track else {
            activeTrackId = nil
            lastReportedTrackId = nil
            infoCenter.nowPlayingInfo = nil
            if lastPlaybackState != .stopped {
                lastPlaybackState = .stopped
                infoCenter.playbackState = .stopped
            }
            return
        }

        if activeTrackId != track.id {
            failedArtworkURL = nil
        }
        activeTrackId = track.id

        let cachedArtwork = cachedArtwork(for: track)
        writeNowPlayingInfoIfNeeded(
            track: track,
            isPlaying: isPlaying,
            position: position,
            duration: duration,
            playbackRate: playbackRate,
            cachedArtwork: cachedArtwork,
            infoCenter: infoCenter
        )

        let nextState: MPNowPlayingPlaybackState = isPlaying ? .playing : .paused
        if lastPlaybackState != nextState {
            lastPlaybackState = nextState
            infoCenter.playbackState = nextState
        }

        prefetchArtworkIfNeeded(for: track)
    }

    private func cachedArtwork(for track: Track) -> MPMediaItemArtwork? {
        guard let artURL = track.highResArtworkURL, let cached = artworkCache[artURL] else {
            return nil
        }
        touchArtwork(artURL)
        return cached
    }

    // swiftlint:disable:next function_parameter_count
    private func writeNowPlayingInfoIfNeeded(
        track: Track,
        isPlaying: Bool,
        position: TimeInterval,
        duration: TimeInterval,
        playbackRate: Float,
        cachedArtwork: MPMediaItemArtwork?,
        infoCenter: MPNowPlayingInfoCenter
    ) {
        let now = Date()
        let effectiveRate = isPlaying ? Double(playbackRate) : 0.0
        let predictedPos: TimeInterval
        if lastReportedIsPlaying {
            predictedPos = lastReportedPosition + max(0, now.timeIntervalSince(lastReportedTimestamp)) * Double(lastReportedRate)
        } else {
            predictedPos = lastReportedPosition
        }
        let needsInfoWrite = lastReportedTrackId != track.id
            || lastReportedIsPlaying != isPlaying
            || abs(lastReportedRate - playbackRate) > 0.01
            || abs(lastReportedDuration - duration) > 0.5
            || lastReportedHadArtwork != (cachedArtwork != nil)
            || abs(predictedPos - position) > 1.5

        guard needsInfoWrite else { return }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artistDisplay,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: position,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: effectiveRate,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
        ]
        if let album = track.album?.name {
            info[MPMediaItemPropertyAlbumTitle] = album
        }
        if let cachedArtwork {
            info[MPMediaItemPropertyArtwork] = cachedArtwork
        }
        infoCenter.nowPlayingInfo = info

        lastReportedTrackId = track.id
        lastReportedIsPlaying = isPlaying
        lastReportedRate = playbackRate
        lastReportedDuration = duration
        lastReportedPosition = position
        lastReportedTimestamp = now
        lastReportedHadArtwork = cachedArtwork != nil
    }

    private func prefetchArtworkIfNeeded(for track: Track) {
        guard let artURL = track.highResArtworkURL,
              artworkCache[artURL] == nil,
              artURL != failedArtworkURL,
              !inFlightArtworkURLs.contains(artURL) else {
            return
        }
        inFlightArtworkURLs.insert(artURL)
        let expectedTrackId = track.id
        let session = self.session
        Task.detached(priority: .utility) {
            let cgImage = await Self.fetchDownsampledArtworkCGImage(url: artURL, session: session)
            let artwork = cgImage.map { Self.makeArtwork(from: $0) }
            await MainActor.run {
                self.inFlightArtworkURLs.remove(artURL)
                guard let artwork else {
                    // Updates arrive about once a second; don't refetch a broken URL each time.
                    self.failedArtworkURL = artURL
                    return
                }
                self.storeArtwork(artwork, for: artURL)
                guard self.activeTrackId == expectedTrackId else { return }
                var current = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
                current[MPMediaItemPropertyArtwork] = artwork
                MPNowPlayingInfoCenter.default().nowPlayingInfo = current
                self.lastReportedHadArtwork = true
            }
        }
    }

    private nonisolated static func makeArtwork(from cgImage: CGImage) -> MPMediaItemArtwork {
        let size = CGSize(width: cgImage.width, height: cgImage.height)
        return MPMediaItemArtwork(boundsSize: size) { _ in
            #if canImport(AppKit)
            NSImage(cgImage: cgImage, size: size)
            #else
            UIImage(cgImage: cgImage)
            #endif
        }
    }

    private func touchArtwork(_ url: URL) {
        if let idx = artworkCacheOrder.firstIndex(of: url), idx != artworkCacheOrder.count - 1 {
            artworkCacheOrder.remove(at: idx)
            artworkCacheOrder.append(url)
        }
    }

    private func storeArtwork(_ artwork: MPMediaItemArtwork, for url: URL) {
        if let idx = artworkCacheOrder.firstIndex(of: url) {
            artworkCacheOrder.remove(at: idx)
        }
        artworkCacheOrder.append(url)
        artworkCache[url] = artwork
        while artworkCacheOrder.count > maxCachedArtworks {
            let evicted = artworkCacheOrder.removeFirst()
            artworkCache.removeValue(forKey: evicted)
        }
    }

    private nonisolated static func fetchDownsampledArtworkCGImage(url: URL, session: ProxiedSession) async -> CGImage? {
        var request = URLRequest(url: url)
        request.cachePolicy = .returnCacheDataElseLoad
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              !data.isEmpty else {
            return nil
        }
        let sourceOpts: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOpts as CFDictionary) else {
            return nil
        }
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 512
        ]
        if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOpts as CFDictionary) {
            return cgImage
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
