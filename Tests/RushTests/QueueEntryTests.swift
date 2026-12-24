import Testing
@testable import RushCore

struct QueueEntryTests {
    private func queue(_ ids: String) -> [Track] {
        ids.split(separator: " ").map { Track(id: String($0), title: String($0)) }
    }

    @Test("A queue row keeps its identity when the songs before it leave")
    func identityStays() {
        let before = QueueEntry.list(queue("a b c"))
        let after = QueueEntry.list(queue("b c"))
        #expect(after.map(\.id) == Array(before.map(\.id).dropFirst()))
        #expect(after.map(\.index) == [0, 1])
    }

    @Test("A song queued twice has two identities")
    func copies() {
        #expect(Set(QueueEntry.list(queue("a b a")).map(\.id)).count == 3)
    }
}
