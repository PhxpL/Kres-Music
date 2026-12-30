import RushCore
import SwiftUI

/// Compact bookmark button + popover for saving and jumping to timestamped Track Moments.
struct TrackMomentsButton: View {
    @Environment(AppState.self) private var appState
    @State private var isPresented = false
    @State private var moments: [TrackMoment] = []
    @State private var draftNote = ""

    private var track: Track? { appState.engine.currentTrack }

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: moments.isEmpty ? "bookmark" : "bookmark.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(moments.isEmpty ? .white.opacity(0.85) : appState.accent)
                    .frame(width: 28, height: 28)

                if !moments.isEmpty {
                    Text("\(min(moments.count, 99))")
                        .font(.kres(10, weight: .bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(.white, in: Capsule())
                        .offset(x: 4, y: -2)
                }
            }
        }
        .buttonStyle(.plain)
        .help("Track Moments")
        .accessibilityLabel(moments.isEmpty ? "Track Moments" : "Track Moments, \(moments.count) saved")
        .disabled(track == nil)
        .task(id: track?.id) {
            await reloadMoments()
        }
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            momentsPopoverContent
                .frame(width: 300)
                .padding(14)
        }
    }

    private var momentsPopoverContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Moments", systemImage: "bookmark.fill")
                    .font(.kres(14, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text(formatTimestamp(appState.engine.interpolatedPosition()))
                    .font(.kres(11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(RushTheme.secondaryText)
            }

            HStack(spacing: 8) {
                TextField("Add a note (optional)", text: $draftNote)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        saveCurrentMoment()
                    }
                Button("Save") {
                    saveCurrentMoment()
                }
                .buttonStyle(.borderedProminent)
                .disabled(track == nil)
            }

            if moments.isEmpty {
                Text("Save favorite moments on this track to jump right back anytime.")
                    .font(.kres(12))
                    .foregroundStyle(RushTheme.secondaryText)
                    .padding(.vertical, 8)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(moments) { moment in
                            momentRow(moment)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
    }

    private func momentRow(_ moment: TrackMoment) -> some View {
        HStack(spacing: 8) {
            Button {
                appState.engine.seek(to: moment.timestampSeconds)
                isPresented = false
            } label: {
                HStack(spacing: 8) {
                    Text(formatTimestamp(moment.timestampSeconds))
                        .font(.kres(11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(appState.accent)
                        .frame(width: 40, alignment: .leading)

                    VStack(alignment: .leading, spacing: 2) {
                        if !moment.note.isEmpty {
                            Text(moment.note)
                                .font(.kres(12, weight: .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                        }
                        if let snippet = moment.lyricSnippet, !snippet.isEmpty {
                            Text(snippet)
                                .font(.kres(11))
                                .foregroundStyle(RushTheme.secondaryText)
                                .lineLimit(1)
                        } else if moment.note.isEmpty {
                            Text("Saved moment")
                                .font(.kres(11))
                                .foregroundStyle(RushTheme.secondaryText)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                removeMoment(moment)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(RushTheme.secondaryText)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete moment at \(formatTimestamp(moment.timestampSeconds))")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RushTheme.surfaceCard, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func reloadMoments() async {
        guard let trackId = track?.id else {
            moments = []
            return
        }
        moments = await TrackMomentsStore.shared.moments(for: trackId)
    }

    private func saveCurrentMoment() {
        guard let trackId = track?.id else { return }
        let timestamp = appState.engine.interpolatedPosition()
        let note = draftNote
        let activeLyric: String? = {
            guard let index = appState.activeLyricLineIndex,
                  let lines = appState.currentLyrics?.lines,
                  lines.indices.contains(index) else {
                return nil
            }
            return lines[index].text
        }()
        draftNote = ""
        Task {
            _ = await TrackMomentsStore.shared.add(
                trackId: trackId,
                at: timestamp,
                note: note,
                lyricSnippet: activeLyric
            )
            await reloadMoments()
        }
    }

    private func removeMoment(_ moment: TrackMoment) {
        Task {
            await TrackMomentsStore.shared.remove(trackId: moment.trackId, momentId: moment.id)
            await reloadMoments()
        }
    }

    private func formatTimestamp(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Compact button + popover for saving and restoring ephemeral Queue Snapshots.
struct QueueSnapshotsButton: View {
    @Environment(AppState.self) private var appState
    @State private var isPresented = false
    @State private var snapshots: [QueueSnapshot] = []
    @State private var draftName = ""

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .help("Queue Snapshots")
        .accessibilityLabel("Queue Snapshots")
        .task(id: isPresented) {
            if isPresented {
                snapshots = await QueueSnapshotStore.shared.list()
            }
        }
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            snapshotsPopoverContent
                .frame(width: 310)
                .padding(14)
        }
    }

    private var snapshotsPopoverContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Saved Sessions", systemImage: "square.stack.fill")
                .font(.kres(14, weight: .semibold))
                .foregroundStyle(.white)

            HStack(spacing: 8) {
                TextField("Session name", text: $draftName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { saveCurrentSession() }
                Button("Save") {
                    saveCurrentSession()
                }
                .buttonStyle(.borderedProminent)
                .disabled(appState.engine.queue.isEmpty)
            }

            if snapshots.isEmpty {
                Text("Save your current queue and position to resume it later.")
                    .font(.kres(12))
                    .foregroundStyle(RushTheme.secondaryText)
                    .padding(.vertical, 8)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(snapshots) { snapshot in
                            snapshotRow(snapshot)
                        }
                    }
                }
                .frame(maxHeight: 240)
            }
        }
    }

    private func snapshotRow(_ snapshot: QueueSnapshot) -> some View {
        HStack(spacing: 8) {
            Button {
                restoreSession(snapshot)
                isPresented = false
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(snapshot.name)
                        .font(.kres(12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(snapshot.tracks.count) tracks · \(snapshot.savedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.kres(11))
                        .foregroundStyle(RushTheme.secondaryText)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                deleteSession(snapshot)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(RushTheme.secondaryText)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete session \(snapshot.name)")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RushTheme.surfaceCard, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func saveCurrentSession() {
        let engine = appState.engine
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackName = engine.currentTrack.map { "From \($0.title)" } ?? "Session"
        draftName = ""
        Task {
            _ = await QueueSnapshotStore.shared.save(
                name: name.isEmpty ? fallbackName : name,
                tracks: engine.queue,
                currentIndex: engine.currentIndex,
                positionSeconds: engine.interpolatedPosition(),
                isShuffleEnabled: engine.isShuffleEnabled,
                repeatMode: engine.repeatMode
            )
            snapshots = await QueueSnapshotStore.shared.list()
        }
    }

    private func restoreSession(_ snapshot: QueueSnapshot) {
        let engine = appState.engine
        let targetIndex = min(max(0, snapshot.currentIndex), max(0, snapshot.tracks.count - 1))
        guard snapshot.tracks.indices.contains(targetIndex) else { return }
        engine.isShuffleEnabled = snapshot.isShuffleEnabled
        engine.repeatMode = snapshot.repeatMode
        engine.play(track: snapshot.tracks[targetIndex], inQueue: snapshot.tracks)
        if snapshot.positionSeconds > 1 {
            let seekTarget = snapshot.positionSeconds
            Task {
                try? await Task.sleep(for: .milliseconds(350))
                engine.seek(to: seekTarget)
            }
        }
    }

    private func deleteSession(_ snapshot: QueueSnapshot) {
        Task {
            await QueueSnapshotStore.shared.remove(id: snapshot.id)
            snapshots = await QueueSnapshotStore.shared.list()
        }
    }
}
