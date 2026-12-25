import KresCoreBindings
import RushCore
import SwiftUI

/// The parts of Replay. The overview is what it always was; the others belong to KresMusic Pro.
enum ReplayPage: String, CaseIterable, Identifiable {
    case overview, habits, timeMachine, artistCards

    var id: String { rawValue }

    var name: LocalizedStringKey {
        switch self {
        case .overview: "Overview"
        case .habits: "Habits"
        case .timeMachine: "Time Machine"
        case .artistCards: "Artist Cards"
        }
    }
}

extension HeardSong {
    init(_ play: FfiPlay) {
        self.init(
            trackId: play.trackId, title: play.title, artist: play.artist,
            startedAt: Date(timeIntervalSince1970: TimeInterval(play.startedAt)),
            seconds: Double(play.listenedMs) / 1000, isWhole: play.completed
        )
    }
}

/// The history keeps names and ids only, so covers come from the song's id.
enum SongThumbnail {
    static func url(for id: String, isLarge: Bool = false) -> URL? {
        guard id.count == 11 else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(id)/\(isLarge ? "hqdefault" : "mqdefault").jpg")
    }
}

// MARK: - Habits

struct HabitsPage: View {
    @Environment(AppState.self) private var appState
    let habits: ListeningHabits

    var body: some View {
        if habits.minutes <= 0 {
            NoReplayYet()
        } else {
            Grid(horizontalSpacing: 14, verticalSpacing: 14) {
                GridRow {
                    card("Minutes a day") {
                        figure(Text((habits.minutes / Double(max(habits.days.count, 1))).rounded(), format: .number))
                        if let comparison { note(comparison) }
                    }
                    card("Days in a row") {
                        figure(Text(habits.streak, format: .number))
                        note(Text("Longest: \(habits.longestStreak)"))
                    }
                    card("Heard to the end") {
                        figure(Text(habits.wholeShare, format: .percent.precision(.fractionLength(0))))
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            chart("Every day") {
                let days = weeks
                Bars(
                    values: days.map(\.minutes),
                    names: days.map { Text($0.date, format: .dateTime.day().month(.abbreviated)) },
                    shownNames: Set([0, days.count / 2, days.count - 1])
                )
            }
            HStack(alignment: .top, spacing: 14) {
                chart("Time of day") {
                    Bars(
                        values: habits.minutesByHour, names: (0..<24).map { Text(Self.hour($0), format: .dateTime.hour()) },
                        shownNames: [0, 6, 12, 18]
                    )
                }
                chart("Day of the week") {
                    Bars(values: habits.minutesByWeekday, names: Self.weekdays.map { Text(verbatim: $0) }, shownNames: Set(0..<7))
                }
            }
            if !habits.newArtists.isEmpty {
                card("New artists") {
                    figure(Text(habits.newArtists.count, format: .number))
                    Text(verbatim: habits.newArtists.prefix(12).formatted(.list(type: .and)))
                        .font(.kres(13))
                        .foregroundStyle(.white.opacity(0.86))
                }
            }
        }
    }

    /// Single days while they fit, and weeks after that.
    private var weeks: [ListeningHabits.Day] {
        guard habits.days.count > 62 else { return habits.days }
        return stride(from: 0, to: habits.days.count, by: 7).map { start in
            let week = habits.days[start..<min(start + 7, habits.days.count)]
            return .init(date: week[start].date, minutes: week.reduce(0) { $0 + $1.minutes })
        }
    }

    private var comparison: Text? {
        guard let before = habits.minutesBefore, before >= 1 else { return nil }
        let change = habits.minutes / before - 1
        return Text("\(change.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always()))) from before")
    }

    private static func hour(_ hour: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) ?? Date()
    }

    private static var weekdays: [String] {
        let calendar = Calendar.current
        let names = calendar.shortStandaloneWeekdaySymbols
        return (0..<7).map { names[($0 + calendar.firstWeekday - 1) % 7] }
    }

    private func figure(_ value: Text) -> some View {
        value.font(.kres(24, weight: .bold)).monospacedDigit().foregroundStyle(.white)
    }

    private func note(_ text: Text) -> some View {
        text.font(.kres(11)).monospacedDigit().foregroundStyle(RushTheme.secondaryText)
    }

    private func card(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        let content = content()
        return OpaqueContentCard {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.kres(11, weight: .medium)).foregroundStyle(RushTheme.secondaryText)
                content
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
    }

    private func chart(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        let content = content()
        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.kres(14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.88))
                .accessibilityAddTraits(.isHeader)
            OpaqueContentCard { content.padding(16) }
        }
    }
}

/// Minutes as bars, with the number of the one under the pointer.
private struct Bars: View {
    @Environment(AppState.self) private var appState
    let values: [Double]
    let names: [Text]
    let shownNames: Set<Int>
    @State private var pointed: Int?

    var body: some View {
        let highest = max(values.max() ?? 0, 1)
        let shown = pointed ?? values.indices.max { values[$0] < values[$1] }
        VStack(alignment: .leading, spacing: 8) {
            if let shown, values.indices.contains(shown) {
                HStack(spacing: 0) {
                    names[shown]
                    Text(verbatim: " · ")
                    Text("\(Int(values[shown].rounded())) min")
                }
                    .font(.kres(11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(RushTheme.secondaryText)
            }
            HStack(alignment: .bottom, spacing: values.count > 40 ? 1.5 : 3) {
                ForEach(values.indices, id: \.self) { index in
                    UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous)
                        .fill(values[index] > 0 ? AnyShapeStyle(appState.accent.opacity(shown == index ? 1 : 0.62)) : AnyShapeStyle(.white.opacity(0.10)))
                        .frame(height: max(2, 96 * values[index] / highest))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .contentShape(Rectangle())
                        .onHover { pointed = $0 ? index : (pointed == index ? nil : pointed) }
                        .accessibilityElement()
                        .accessibilityLabel(names[index])
                        .accessibilityValue(Text("\(Int(values[index].rounded())) min"))
                }
            }
            .frame(height: 96)
            HStack(spacing: 0) {
                ForEach(values.indices, id: \.self) { index in
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: 13)
                        .overlay(alignment: index == 0 ? .leading : index == values.count - 1 ? .trailing : .center) {
                            if shownNames.contains(index) {
                                names[index].font(.kres(10)).foregroundStyle(RushTheme.secondaryText).lineLimit(1).fixedSize()
                            }
                        }
                }
            }
            .accessibilityHidden(true)
        }
    }
}

// MARK: - Time Machine

struct TimeMachinePage: View {
    @Environment(AppState.self) private var appState
    let machine: TimeMachine
    @State private var saving: TimeMachine.When?
    @State private var problem: String?

    var body: some View {
        if machine.stops.isEmpty {
            ContentUnavailableView(
                "Nothing from Back Then Yet",
                systemImage: "clock.arrow.circlepath",
                description: Text("Keep listening. After a week the first songs come back here, and in a year you can return to today.")
            )
            .readableNotice()
            .frame(maxWidth: .infinity, minHeight: 280)
        } else {
            if let problem {
                Text(verbatim: problem).font(.kres(12)).foregroundStyle(.orange)
            }
            ForEach(machine.stops) { stop in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: name(stop.when))
                                .font(RushTheme.sectionTitle(18))
                                .foregroundStyle(.white)
                                .accessibilityAddTraits(.isHeader)
                            Group {
                                if let date = stop.date {
                                    Text(date, format: .dateTime.day().month(.wide).year())
                                } else {
                                    Text("You played these a lot, and not for two months")
                                }
                            }
                            .font(.kres(12))
                            .foregroundStyle(RushTheme.secondaryText)
                        }
                        Spacer()
                        Button("Play", systemImage: "play.fill") { play(stop) }
                            .buttonStyle(.rushProminent)
                        if appState.isSignedIn {
                            Button(saving == stop.when ? "Saving…" : "Save as Playlist", systemImage: "plus") { save(stop) }
                                .buttonStyle(.rush)
                                .disabled(saving != nil)
                        }
                    }
                    .controlSize(.small)

                    OpaqueContentCard {
                        ForEach(Array(stop.songs.prefix(8).enumerated()), id: \.element.id) { index, song in
                            if index > 0 { Divider().opacity(0.14).padding(.leading, 66) }
                            row(song, in: stop)
                        }
                    }
                }
            }
        }
    }

    private func row(_ song: TimeMachine.Song, in stop: TimeMachine.Stop) -> some View {
        Button { play(stop, from: song) } label: {
            HStack(spacing: 12) {
                ArtworkImage(url: SongThumbnail.url(for: song.trackId), cornerRadius: 6, targetSize: 40)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: song.title).font(.kres(13, weight: .semibold)).foregroundStyle(.white)
                    if let artist = song.artist {
                        Text(verbatim: artist).font(.kres(11)).foregroundStyle(RushTheme.secondaryText)
                    }
                }
                .lineLimit(1)
                Spacer()
                Text(verbatim: "\(song.plays)×")
                    .font(.kres(11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(RushTheme.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(RushPressStyle(pressedScale: 0.99))
    }

    private func name(_ when: TimeMachine.When) -> String {
        switch when {
        case .weekAgo: String(localized: "A week ago")
        case .monthsAgo(1): String(localized: "A month ago")
        case .monthsAgo(let months): String(localized: "\(months) months ago")
        case .yearsAgo(1): String(localized: "A year ago")
        case .yearsAgo(let years): String(localized: "\(years) years ago")
        case .forgotten: String(localized: "Forgotten favorites")
        }
    }

    private func tracks(_ stop: TimeMachine.Stop) -> [Track] {
        stop.songs.filter { $0.trackId.count == 11 }.map(Track.init(heard:))
    }

    private func play(_ stop: TimeMachine.Stop, from song: TimeMachine.Song? = nil) {
        let tracks = tracks(stop)
        guard let first = song.map({ song in tracks.first { $0.id == song.trackId } }) ?? tracks.first else { return }
        appState.engine.play(track: first, inQueue: tracks)
    }

    private func save(_ stop: TimeMachine.Stop) {
        let ids = tracks(stop).map(\.id)
        guard !ids.isEmpty else { return }
        var title = name(stop.when)
        if let date = stop.date { title += " · " + date.formatted(.dateTime.day().month(.abbreviated).year()) }
        saving = stop.when
        problem = nil
        // The page may be gone by the time the library reloads, so hold the state itself.
        let appState = appState
        Task {
            do {
                _ = try await InnerTubeClient.shared.createPlaylist(title: title, videoIds: ids)
                await appState.loadUserLibrary()
            } catch {
                problem = error.localizedDescription
            }
            saving = nil
        }
    }
}

extension Track {
    init(heard song: TimeMachine.Song) {
        self.init(
            id: song.trackId, title: song.title, artists: song.artist.map { [ArtistRef(name: $0)] } ?? [],
            artworkURL: SongThumbnail.url(for: song.trackId)
        )
    }
}

// MARK: - Artist cards

struct ArtistCardsPage: View {
    @Environment(AppState.self) private var appState
    let cards: [ArtistCard]
    @State private var shared: ArtistCard?

    var body: some View {
        let earned = cards.filter { $0.tier != nil }
        let coming = cards.filter { $0.tier == nil }.prefix(6)
        if cards.isEmpty {
            NoReplayYet()
        } else {
            if earned.isEmpty {
                Text("Play five songs of an artist to get their first card.")
                    .font(.kres(13))
                    .foregroundStyle(RushTheme.secondaryText)
            } else {
                Text("\(earned.count) collected")
                    .font(.kres(14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 220), spacing: 16)], alignment: .leading, spacing: 16) {
                    ForEach(earned) { card in
                        Button { shared = card } label: { ArtistCardFace(card: card) }
                            .buttonStyle(RushPressStyle())
                            .contextMenu {
                                Button("Share…") { shared = card }
                                Button("Open Artist") { appState.openArtist(id: nil, name: card.artist) }
                            }
                    }
                }
            }
            if !coming.isEmpty {
                Text("Almost there")
                    .font(.kres(14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .accessibilityAddTraits(.isHeader)
                OpaqueContentCard {
                    ForEach(Array(coming)) { card in
                        HStack(spacing: 12) {
                            Text(verbatim: card.artist).font(.kres(13, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                            Spacer()
                            TierProgress(share: card.progress, color: appState.accent).frame(width: 120)
                            Text(verbatim: "\(card.plays)/\(card.next?.plays ?? card.plays)")
                                .font(.kres(11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(RushTheme.secondaryText)
                                .frame(width: 34, alignment: .trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Color.clear.frame(height: 0).sheet(item: $shared) { ArtistCardSheet(card: $0) }
        }
    }
}

extension ArtistCard.Tier {
    var name: LocalizedStringKey {
        switch self {
        case .bronze: "Bronze"
        case .silver: "Silver"
        case .gold: "Gold"
        case .diamond: "Diamond"
        }
    }

    /// The frame, from its light to its dark side.
    var metal: [Color] {
        switch self {
        case .bronze: [Color(red: 0.93, green: 0.70, blue: 0.50), Color(red: 0.55, green: 0.32, blue: 0.18)]
        case .silver: [Color(red: 0.95, green: 0.96, blue: 0.98), Color(red: 0.55, green: 0.59, blue: 0.66)]
        case .gold: [Color(red: 1.00, green: 0.90, blue: 0.55), Color(red: 0.74, green: 0.52, blue: 0.13)]
        case .diamond: [Color(red: 0.80, green: 0.97, blue: 1.00), Color(red: 0.64, green: 0.55, blue: 0.96)]
        }
    }
}

private struct TierProgress: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { box in
            Capsule().fill(.white.opacity(0.14))
            Capsule().fill(color).frame(width: max(box.size.height, box.size.width * share))
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

/// A card in the collection.
struct ArtistCardFace: View {
    let card: ArtistCard

    var body: some View {
        let metal = card.tier?.metal ?? [.gray, .gray]
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { ArtworkImage(url: SongThumbnail.url(for: card.topSongId), cornerRadius: 0) }
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: card.artist).font(.kres(15, weight: .bold)).foregroundStyle(.white)
                HStack(spacing: 5) {
                    if let tier = card.tier { Text(tier.name).foregroundStyle(metal[0]) }
                    Text("\(card.plays) plays").foregroundStyle(RushTheme.secondaryText).monospacedDigit()
                }
                .font(.kres(11, weight: .semibold))
            }
            .lineLimit(1)
            TierProgress(share: card.progress, color: metal[0])
        }
        .padding(11)
        .background(RushTheme.elevatedSurface, in: shape)
        .overlay {
            shape.strokeBorder(LinearGradient(colors: metal, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2)
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

/// The picture to share.
struct ArtistCardPoster: View {
    static let size = CGSize(width: 1080, height: 1920)

    let card: ArtistCard
    let backdrop: Image
    let cover: PlatformImage?

    var body: some View {
        let metal = card.tier?.metal ?? [.gray, .gray]
        ZStack {
            backdrop.resizable().frame(width: Self.size.width, height: Self.size.height)
            VStack(alignment: .leading, spacing: 46) {
                if let cover {
                    Image(platformImage: cover)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 800, height: 800)
                        .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 10) {
                    if let tier = card.tier {
                        Text(tier.name).font(.system(size: 42, weight: .bold)).foregroundStyle(metal[0])
                    }
                    Text(verbatim: card.artist).font(.system(size: 88, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.5)
                }
                HStack(alignment: .top, spacing: 50) {
                    figure(Text(card.plays, format: .number), "plays")
                    figure(Text(card.minutes, format: .number), "minutes")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Since \(card.firstHeard.formatted(date: .long, time: .omitted))")
                    Text(verbatim: card.topSong).fontWeight(.bold).foregroundStyle(.white)
                }
                .font(.system(size: 36, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(1)
                Spacer(minLength: 0)
                KresMark(height: 48)
            }
            .foregroundStyle(.white)
            .padding(70)
            .frame(width: 940, height: 1640, alignment: .topLeading)
            .background(.black.opacity(0.36), in: RoundedRectangle(cornerRadius: 80, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 80, style: .continuous)
                    .strokeBorder(LinearGradient(colors: metal, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 12)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private func figure(_ value: Text, _ unit: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            value.font(.system(size: 104, weight: .heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
            Text(unit).font(.system(size: 36, weight: .medium)).foregroundStyle(.white.opacity(0.72))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ArtistCardSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let card: ArtistCard
    @State private var cover: PlatformImage?
    @State private var backdrop: CGImage?

    var body: some View {
        VStack(spacing: 14) {
            Text("Artist Cards")
                .font(.kres(17, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            CardPreview(size: ArtistCardPoster.size, fitting: CGSize(width: 300, height: 500)) { poster }
            HStack {
                CardButtons(name: card.artist) { [poster] in CardExport.image(of: poster) }
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.rushProminent)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .sheetSize(width: 480)
        .buttonStyle(.rush)
        .background(RushTheme.elevatedSurface)
        .preferredColorScheme(.dark)
        .task {
            var palette = appState.palette
            if let url = SongThumbnail.url(for: card.topSongId, isLarge: true) {
                cover = await ImageCache.shared.image(for: url, maxPixelSize: 1024).flatMap(ReplayShareSheet.middleSquare)
                palette = await ArtworkColorExtractor.shared.palette(for: url)
            }
            backdrop = CardExport.image(of: CardBackdrop(style: .cover, cover: cover, palette: palette, size: ArtistCardPoster.size))
        }
    }

    private var poster: ArtistCardPoster {
        ArtistCardPoster(
            card: card,
            backdrop: backdrop.map { Image(decorative: $0, scale: 1) } ?? Image(size: CGSize(width: 1, height: 1)) { _ in },
            cover: cover
        )
    }
}

struct NoReplayYet: View {
    var body: some View {
        ContentUnavailableView(
            "No Replay Data Yet",
            systemImage: "chart.bar",
            description: Text("A song counts after 30 seconds. A Private Session is not counted.")
        )
        .readableNotice()
        .frame(maxWidth: .infinity, minHeight: 280)
    }
}
