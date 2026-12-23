/// Queue arithmetic for party guests' songs, which wait right after the song playing whatever the
/// host does to the rest of the queue.
enum HeldSongs {
    /// The song playing, or the one fading in during a crossfade, which may have wrapped to the start.
    static func leadIndex(queue: [Track], currentIndex: Int, incoming: Track?) -> Int {
        guard let incoming else { return currentIndex }
        let isIncoming = { (index: Int) in queue[index].id == incoming.id }
        return queue.indices.dropFirst(currentIndex + 1).first(where: isIncoming)
            ?? queue.indices.prefix(currentIndex).first(where: isIncoming)
            ?? currentIndex
    }

    /// Leaves out the current song, which lies ahead of the lead when a crossfade wraps to the start.
    static func upcoming(queue: [Track], currentIndex: Int, leadIndex: Int, held: Set<String>) -> [Track] {
        line(queue: queue, currentIndex: currentIndex, leadIndex: leadIndex, held: held).map { queue[$0] }
    }

    private static func line(queue: [Track], currentIndex: Int, leadIndex: Int, held: Set<String>) -> [Int] {
        queue.indices.dropFirst(leadIndex + 1).filter { $0 != currentIndex && held.contains(queue[$0].id) }
    }

    /// Puts `track` before the guest song that is `offset`th in line, or after the ones before that.
    /// A song that the host dragged below their own (`moved`) keeps its place, but nobody has to
    /// wait behind it.
    static func inserting(
        _ track: Track,
        at offset: Int,
        queue: [Track],
        currentIndex: Int,
        held: Set<String>,
        moved: Set<String> = [],
        incoming: Track?
    ) -> (queue: [Track], currentIndex: Int) {
        let lead = queue.isEmpty ? 0 : leadIndex(queue: queue, currentIndex: currentIndex, incoming: incoming)
        var (queue, currentIndex) = removing([track.id], from: queue, except: [currentIndex, lead], currentIndex: currentIndex)
        guard !queue.isEmpty else { return ([track], 0) }

        let newLead = leadIndex(queue: queue, currentIndex: currentIndex, incoming: incoming)
        let line = line(queue: queue, currentIndex: currentIndex, leadIndex: newLead, held: held)
        let counts = line.enumerated().map { place, index in
            index == newLead + 1 + place || !moved.contains(queue[index].id)
        }
        let target = if line.indices.contains(offset), counts[offset] {
            line[offset]
        } else {
            (line.indices.prefix(offset).last { counts[$0] }.map { line[$0] } ?? newLead) + 1
        }
        queue.insert(track, at: target)
        if target <= currentIndex { currentIndex += 1 }
        return (queue, currentIndex)
    }

    /// Takes `songs` out of `queue` and puts them, in order, right after `index`'s song.
    static func placing(_ songs: [Track], in queue: [Track], after index: Int) -> (queue: [Track], currentIndex: Int) {
        guard queue.indices.contains(index) else { return (queue, index) }
        var (queue, index) = removing(Set(songs.map(\.id)), from: queue, except: [index], currentIndex: index)
        queue.insert(contentsOf: songs, at: index + 1)
        return (queue, index)
    }

    private static func removing(
        _ ids: Set<String>,
        from queue: [Track],
        except kept: Set<Int>,
        currentIndex: Int
    ) -> (queue: [Track], currentIndex: Int) {
        let removed = Set(queue.indices.filter { ids.contains(queue[$0].id) && !kept.contains($0) })
        return (
            queue.indices.filter { !removed.contains($0) }.map { queue[$0] },
            currentIndex - removed.count { $0 < currentIndex }
        )
    }
}
