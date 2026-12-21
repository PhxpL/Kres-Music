import SwiftUI
import RushCore

public struct ContentView: View {
    @Environment(DualDeckAudioEngine.self) private var audio
    @State private var searchQuery = ""
    @State private var selectedTab = 0
    @State private var results: [Track] = []
    @State private var isSearching = false
    @State private var searchError: String?

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                searchView
                    .navigationTitle("KresMusic")
            }
            .tabItem {
                Label("Search", systemImage: "magnifyingglass")
            }
            .tag(0)

            NavigationStack {
                nowPlayingView
                    .navigationTitle("Now Playing")
            }
            .tabItem {
                Label("Playing", systemImage: "waveform")
            }
            .tag(1)
        }
    }

    private var searchView: some View {
        List {
            if let searchError {
                Text(searchError)
                    .foregroundStyle(.red)
                    .font(.footnote)
            }
            if isSearching {
                ProgressView("Searching YouTube Music…")
                    .frame(maxWidth: .infinity, alignment: .center)
                    .listRowSeparator(.hidden)
            }
            ForEach(results) { track in
                Button {
                    audio.play(track: track, inQueue: results)
                    selectedTab = 1
                } label: {
                    HStack(spacing: 12) {
                        AsyncImage(url: track.mediumArtworkURL) { image in
                            image.resizable().scaledToFill()
                        } placeholder: {
                            Color.secondary.opacity(0.2)
                        }
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.headline)
                                .lineLimit(1)
                            Text(track.artistDisplay)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .searchable(text: $searchQuery, prompt: "Songs, artists, albums")
        .onSubmit(of: .search) {
            Task { await runSearch() }
        }
    }

    private var nowPlayingView: some View {
        VStack(spacing: 24) {
            Spacer()
            if let track = audio.currentTrack {
                AsyncImage(url: track.highResArtworkURL ?? track.mediumArtworkURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(Color.secondary.opacity(0.2))
                }
                .frame(width: 280, height: 280)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .shadow(radius: 16)

                VStack(spacing: 6) {
                    Text(track.title)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text(track.artistDisplay)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal)

                if let error = audio.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                HStack(spacing: 36) {
                    Button { audio.previous() } label: {
                        Image(systemName: "backward.fill")
                            .font(.title2)
                    }
                    Button { audio.togglePlayPause() } label: {
                        Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 64))
                    }
                    Button { audio.next() } label: {
                        Image(systemName: "forward.fill")
                            .font(.title2)
                    }
                }
                .foregroundStyle(.primary)
            } else {
                ContentUnavailableView(
                    "Nothing Playing",
                    systemImage: "music.note",
                    description: Text("Search for a song to start listening.")
                )
            }
            Spacer()
        }
        .padding()
    }

    private func runSearch() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSearching = true
        searchError = nil
        defer { isSearching = false }
        do {
            results = try await InnerTubeClient.shared.search(query: trimmed, filter: .songs).tracks
        } catch {
            searchError = error.localizedDescription
        }
    }
}
