#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif
import Foundation
import UserNotifications

public actor PlaybackNotificationService {
    public static let shared = PlaybackNotificationService()

    private var lastNotifiedTrackId: String?
    private var authorizationChecked = false
    private var isAuthorized = false

    public func requestAuthorizationIfNeeded() async -> Bool {
        guard Bundle.main.bundleIdentifier != nil else { return false }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional:
            authorizationChecked = true
            isAuthorized = true
            return true
        case .notDetermined:
            let granted = (try? await center.requestAuthorization(options: [.alert])) ?? false
            authorizationChecked = true
            isAuthorized = granted
            return granted
        default:
            authorizationChecked = true
            isAuthorized = false
            return false
        }
    }

    public func notifyTrackChanged(_ track: Track, enabled: Bool) async {
        guard enabled else { return }
        guard Bundle.main.bundleIdentifier != nil else { return }
        guard lastNotifiedTrackId != track.id else { return }

        // Only notify when KresMusic is not the active frontmost app
        let isActive = await MainActor.run {
            #if canImport(AppKit)
            NSApplication.shared.isActive
            #elseif canImport(UIKit)
            UIApplication.shared.applicationState == .active
            #else
            false
            #endif
        }
        guard !isActive else {
            lastNotifiedTrackId = track.id
            return
        }

        if !authorizationChecked {
            _ = await requestAuthorizationIfNeeded()
        }
        guard isAuthorized else { return }

        lastNotifiedTrackId = track.id

        let content = UNMutableNotificationContent()
        content.title = track.title
        content.subtitle = track.artistDisplay
        if let album = track.album?.name, !album.isEmpty {
            content.body = album
        }
        content.sound = nil

        if let artURL = track.mediumArtworkURL,
           let attachment = await makeArtworkAttachment(from: artURL, trackId: track.id) {
            content.attachments = [attachment]
        }

        let request = UNNotificationRequest(
            identifier: "kresmusic.nowplaying",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    private func makeArtworkAttachment(from url: URL, trackId: String) async -> UNNotificationAttachment? {
        var fileURL: URL?
        do {
            let (data, response) = try await ProxiedSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), !data.isEmpty else {
                return nil
            }

            let tempDir = FileManager.default.temporaryDirectory
            let uniqueName = "kresmusic-notif-\(UUID().uuidString)"
            let outData: Data
            let ext: String

            // Convert WebP/any platform image format to JPEG with matching .jpg extension so UNNotificationAttachment accepts it cleanly
            #if canImport(AppKit)
            if let image = NSImage(data: data),
               let tiff = image.tiffRepresentation,
               let bitmap = NSBitmapImageRep(data: tiff),
               let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) {
                outData = jpeg
                ext = "jpg"
            } else {
                outData = data
                let mime = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
                ext = mime.contains("png") ? "png" : "jpg"
            }
            #elseif canImport(UIKit)
            if let image = UIImage(data: data),
               let jpeg = image.jpegData(compressionQuality: 0.85) {
                outData = jpeg
                ext = "jpg"
            } else {
                outData = data
                let mime = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
                ext = mime.contains("png") ? "png" : "jpg"
            }
            #else
            outData = data
            let mime = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
            ext = mime.contains("png") ? "png" : "jpg"
            #endif

            let targetURL = tempDir.appendingPathComponent("\(uniqueName).\(ext)")
            fileURL = targetURL
            try outData.write(to: targetURL, options: .atomic)

            return try UNNotificationAttachment(identifier: "artwork", url: targetURL)
        } catch {
            if let fileURL {
                try? FileManager.default.removeItem(at: fileURL)
            }
            return nil
        }
    }
}
