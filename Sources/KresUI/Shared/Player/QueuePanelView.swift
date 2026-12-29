import RushCore
import SwiftUI
import UniformTypeIdentifiers

/// A queue row with an identity that stays with its song. Rows keyed by index read past the end
/// of the queue after Clear or Remove.
struct QueueEntry: Identifiable, Equatable {
    let id: String
    let index: Int
    let track: Track

    static func list(_ queue: [Track]) -> [QueueEntry] {
        var seen: [String: Int] = [:]
        return queue.enumerated().map { index, track in
            let copy = seen[track.id, default: 0]
            seen[track.id] = copy + 1
            return QueueEntry(id: "\(track.id)#\(copy)", index: index, track: track)
        }
    }
}

/// Shared Queue View styled for `Surface::Glass` (no nested `.glassEffect` inside already-glass panels).
/// Supports drag-and-drop reordering of Up Next items and horizontal swipe actions (Play Next / Remove).
struct QueuePanelView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @State private var draggedIndex: Int?
    /// Set once the drag moves over a row. A long press alone also starts `onDrag` and never ends it.
    @State private var isLifted = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        let engine = appState.engine

        VStack(alignment: .leading, spacing: 0) {
            if engine.queue.isEmpty {
                emptyState
            } else {
                queueScrollContent(engine: engine)
            }
        }
    }

    private var emptyState: some View {
        VStack {
            Spacer()
            ContentUnavailableView(
                "Queue is empty",
                systemImage: "music.note.list",
                description: Text("Play a song or album to fill Up Next.")
            )
            .readableNotice()
            PartyButton()
                .frame(maxWidth: .infinity)
            Spacer()
        }
    }

    private func queueScrollContent(engine: DualDeckAudioEngine) -> some View {
        let entries = QueueEntry.list(engine.queue)
        let upcomingStart = engine.currentIndex + 1

        return ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 6) {
                if let current = engine.currentTrack {
                    sectionHeader("Now Playing")
                    QueueTrackRow(
                        track: current,
                        isCurrent: true,
                        isDraggable: false,
                        accent: appState.accent,
                        isPlaying: engine.isPlaying,
                        addedBy: appState.partyOwner(of: current)
                    ) {
                        engine.playQueueItem(at: engine.currentIndex)
                    }
                }

                upNextHeader
                if upcomingStart < engine.queue.count {
                    upcomingRows(entries: entries.dropFirst(upcomingStart), upcomingStart: upcomingStart, engine: engine)
                }

                if appState.showQueueHistory, engine.currentIndex > 0 {
                    let historyStart = max(0, engine.currentIndex - 25)
                    historyRows(entries: entries[historyStart..<engine.currentIndex], engine: engine)
                }
            }
            .padding(.bottom, 20)
        }
    }

    private var upNextHeader: some View {
        // On one line where the names fit, and under the title where they do not.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                sectionHeader("Up Next")
                Spacer()
                queueButtons
            }
            VStack(alignment: .leading, spacing: 4) {
                sectionHeader("Up Next")
                HStack(spacing: 8) { queueButtons }
            }
        }
        .padding(.top, 10)
        .padding(.trailing, 6)
    }

    private func upcomingRows(entries: ArraySlice<QueueEntry>, upcomingStart: Int, engine: DualDeckAudioEngine) -> some View {
        ForEach(entries) { entry in
            let idx = entry.index
            let track = entry.track
        RushSwipeActionRow(
            leading: RushSwipeActionConfig(
                title: "Play Next",
                systemImage: "text.insert",
                tint: appState.accent
            ) {
                guard idx < engine.queue.count else { return }
                if idx != upcomingStart {
                    withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                        engine.moveQueueItem(from: idx, to: upcomingStart)
                    }
                }
            },
            trailing: RushSwipeActionConfig(
                title: "Remove",
                systemImage: "trash.fill",
                tint: RushTheme.destructive
            ) {
                removeRow(at: idx, engine: engine)
            },
            reduceMotion: reduceMotion,
            content: {
                upcomingRowContent(track: track, idx: idx, engine: engine)
            }
        )
        }
    }

    private func upcomingRowContent(track: Track, idx: Int, engine: DualDeckAudioEngine) -> some View {
        QueueTrackRow(
            track: track,
            isCurrent: false,
            isDraggable: true,
            accent: appState.accent,
            isPlaying: false,
            addedBy: appState.partyOwner(of: track),
            onRemove: { removeRow(at: idx, engine: engine) },
            onSelect: { engine.playQueueItem(at: idx) }
        )
        .opacity(isLifted && draggedIndex == idx ? 0.45 : 1.0)
        // A cancelled drag gets no callback. The pointer moving over a row again means it is over.
        .onHover { hovering in
            if hovering { isLifted = false }
        }
        .onDrag {
            isLifted = false
            draggedIndex = idx
            RushHaptics.alignment()
            return NSItemProvider(object: "\(idx)" as NSString)
        }
        .onDrop(
            of: [.text],
            delegate: QueueReorderDropDelegate(
                targetIndex: idx,
                draggedIndex: $draggedIndex,
                isLifted: $isLifted,
                reduceMotion: reduceMotion,
                engine: engine
            )
        )
    }

    private func historyRows(entries: ArraySlice<QueueEntry>, engine: DualDeckAudioEngine) -> some View {
        Group {
            sectionHeader("Previously Played")
                .padding(.top, 10)
            ForEach(entries) { entry in
                let idx = entry.index
                let track = entry.track
                RushSwipeActionRow(
                    leading: RushSwipeActionConfig(
                        title: "Play Next",
                        systemImage: "text.insert",
                        tint: appState.accent
                    ) {
                        appState.playNext(track)
                    },
                    trailing: RushSwipeActionConfig(
                        title: "Remove",
                        systemImage: "trash.fill",
                        tint: RushTheme.destructive
                    ) {
                        removeRow(at: idx, engine: engine)
                    },
                    reduceMotion: reduceMotion,
                    content: {
                        QueueTrackRow(
                            track: track,
                            isCurrent: false,
                            isDraggable: false,
                            accent: appState.accent,
                            isPlaying: false,
                            onRemove: { removeRow(at: idx, engine: engine) },
                            onSelect: { engine.playQueueItem(at: idx) }
                        )
                        .opacity(0.85)
                    }
                )
            }
        }
    }

    private func removeRow(at index: Int, engine: DualDeckAudioEngine) {
        guard index < engine.queue.count else { return }
        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
            engine.removeFromQueue(at: index)
        }
    }

    @ViewBuilder
    private var queueButtons: some View {
        let engine = appState.engine
        PartyButton()
        KaraokeButton()
        RustGlassInnerButton(
            kind: .choice(isOn: engine.isAutoPlayEnabled, accent: appState.accentFill),
            shape: .capsule,
            help: engine.isAutoPlayEnabled ? "AutoPlay On — Plays similar songs when queue ends" : "AutoPlay Off"
        ) {
            engine.isAutoPlayEnabled.toggle()
            RushHaptics.alignment()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "infinity")
                    .font(.system(size: 10.5, weight: .bold))
                Text("AutoPlay")
                    .lineLimit(1)
                    .fixedSize()
                    .font(.kres(10.5, weight: .semibold))
            }
            .foregroundStyle(choiceText(isOn: engine.isAutoPlayEnabled))
            .padding(.horizontal, SystemDevice.isTouch ? 10 : 8)
            .padding(.vertical, SystemDevice.isTouch ? 7 : 4)
            .contentShape(Capsule())
        }

        if engine.currentIndex + 1 < engine.queue.count {
            RustGlassInnerButton(
                kind: .subtle,
                shape: .capsule,
                help: "Clear Upcoming Queue"
            ) {
                withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
                    engine.clearUpcomingQueue()
                }
                RushHaptics.alignment()
            } label: {
                Text("Clear")
                    .lineLimit(1)
                    .fixedSize()
                    .font(.kres(10.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .contentShape(Capsule())
            }
        }
    }

    private func choiceText(isOn: Bool) -> Color {
        guard isOn else { return .white.opacity(SystemDevice.isTouch ? 0.84 : 0.66) }
        return SystemDevice.isTouch ? appState.onAccent : appState.accent
    }

    private func sectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.kres(12, weight: .semibold))
            .foregroundStyle(.white.opacity(0.68))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Opens the party screen, where the host starts, watches and ends a party.
private struct PartyButton: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if AppFeature.party.isAvailable() {
            RustGlassInnerButton(
                kind: .choice(isOn: appState.isPartyActive, accent: appState.accentFill),
                shape: .capsule,
                help: appState.isPartyActive ? "Show Party" : "Start Party"
            ) {
                PartyWindow.show()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "party.popper.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("Party")
                        .lineLimit(1)
                        .fixedSize()
                        .font(.kres(10.5, weight: .semibold))
                }
                .foregroundStyle(
                    appState.isPartyActive
                        ? (SystemDevice.isTouch ? appState.onAccent : appState.accent)
                        : .white.opacity(SystemDevice.isTouch ? 0.84 : 0.66)
                )
                .padding(.horizontal, SystemDevice.isTouch ? 10 : 8)
                .padding(.vertical, SystemDevice.isTouch ? 7 : 4)
                .contentShape(Capsule())
            }
        }
    }
}

/// Opens or leaves Karaoke directly from the player bar queue controls.
private struct KaraokeButton: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        let isActive = appState.isKaraokeActive
        let hasTrack = appState.engine.currentTrack != nil
        RustGlassInnerButton(
            kind: .choice(isOn: isActive, accent: appState.accentFill),
            shape: .capsule,
            help: isActive ? "Leave Karaoke" : "Start Karaoke"
        ) {
            isActive ? appState.stopKaraoke() : appState.startKaraoke()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "music.microphone")
                    .font(.system(size: 10, weight: .bold))
                Text("Karaoke")
                    .lineLimit(1)
                    .fixedSize()
                    .font(.kres(10.5, weight: .semibold))
            }
            .foregroundStyle(
                isActive
                    ? (SystemDevice.isTouch ? appState.onAccent : appState.accent)
                    : .white.opacity(SystemDevice.isTouch ? 0.84 : 0.66)
            )
            .padding(.horizontal, SystemDevice.isTouch ? 10 : 8)
            .padding(.vertical, SystemDevice.isTouch ? 7 : 4)
            .contentShape(Capsule())
        }
        .disabled(!hasTrack && !isActive)
    }
}

private struct QueueReorderDropDelegate: DropDelegate {
    let targetIndex: Int
    @Binding var draggedIndex: Int?
    @Binding var isLifted: Bool
    let reduceMotion: Bool
    let engine: DualDeckAudioEngine

    func dropEntered(info: DropInfo) {
        if draggedIndex != nil { isLifted = true }
        guard let from = draggedIndex, from != targetIndex else { return }
        withAnimation(RushMotion.ui(reduceMotion: reduceMotion)) {
            engine.moveQueueItem(from: from, to: targetIndex)
            draggedIndex = targetIndex
        }
        RushHaptics.alignment()
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedIndex = nil
        isLifted = false
        return true
    }
}

private struct QueueTrackRow: View {
    let track: Track
    let isCurrent: Bool
    let isDraggable: Bool
    let accent: Color
    let isPlaying: Bool
    /// The party guest whose song this is.
    var addedBy: String?
    var onRemove: (() -> Void)?
    let onSelect: () -> Void

    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var sysReduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var isHovering = false

    private var reduceMotion: Bool { sysReduceMotion || appState.reduceMotionOverride }

    var body: some View {
        let rowShape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        Button(action: onSelect) {
            HStack(spacing: 11) {
                ArtworkImage(url: track.mediumArtworkURL, cornerRadius: 8, targetSize: 42)
                    .frame(width: 42, height: 42)
                    .rushHairlineBorder(RoundedRectangle(cornerRadius: 8, style: .continuous), color: RushTheme.strongHairline)

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.kres(13, weight: isCurrent ? .bold : .medium))
                        .foregroundStyle(isCurrent ? .white : .white.opacity(0.92))
                        .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                    HStack(spacing: 5) {
                        Text(track.artistDisplay)
                            .foregroundStyle(.white.opacity(0.64))
                        if let addedBy {
                            Text("Added by \(addedBy)")
                                .foregroundStyle(accent)
                                .layoutPriority(1)
                        }
                    }
                    .font(.kres(11, weight: .regular))
                    .lineLimit(1)
                }

                Spacer(minLength: 8)

                if isCurrent && isPlaying {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(accent)
                } else if isDraggable && isHovering {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))
                } else {
                    Text(songLength(track.durationSeconds) ?? "")
                        .font(.kres(11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.60))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(rowShape)
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.985))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .background {
            if isCurrent {
                rowShape
                    .fill(accent.opacity(0.20))
                    .overlay {
                        rowShape.fill(Color.white.opacity(isHovering ? 0.08 : 0.04))
                    }
                    .overlay {
                        rowShape.strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.38), Color.white.opacity(0.10), Color.white.opacity(0.22)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.65
                        )
                    }
            } else if isHovering {
                rowShape
                    .fill(Color.white.opacity(0.09))
                    .rushHairlineBorder(rowShape)
            }
        }
        .onHover { hovering in
            withAnimation(RushMotion.hover(reduceMotion: reduceMotion)) {
                isHovering = hovering
            }
        }
        .contextMenu {
            TrackContextMenu(track: track, queue: appState.engine.queue)
            if let onRemove {
                Divider()
                Button("Remove from Queue", systemImage: "trash", role: .destructive, action: onRemove)
            }
        }
    }
}
