/// A queue row with an identity that stays with its song. Rows keyed by index read past the end
/// of the queue after Clear or Remove, which quit the app.
public struct QueueEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let index: Int
    public let track: Track

    public static func list(_ queue: [Track]) -> [QueueEntry] {
        var seen: [String: Int] = [:]
        return queue.enumerated().map { index, track in
            let copy = seen[track.id, default: 0]
            seen[track.id] = copy + 1
            return QueueEntry(id: "\(track.id)#\(copy)", index: index, track: track)
        }
    }
}
