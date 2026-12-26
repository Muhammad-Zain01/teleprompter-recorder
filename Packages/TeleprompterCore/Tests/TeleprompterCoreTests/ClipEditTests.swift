import Testing
@testable import TeleprompterCore

@Suite("Cuts")
struct ClipEditTests {
    private func spans(_ pairs: [(Double, Double)]) -> [TimeSpan] {
        pairs.map { TimeSpan(start: $0.0, end: $0.1) }
    }

    /// Ten seconds, cut at 3 and 5.
    private func cutTwice() -> ClipEdit {
        var edit = ClipEdit(duration: 10)
        edit.cut(at: 5)
        edit.cut(at: 3)
        return edit
    }

    @Test("A cut alone changes nothing")
    func cutAlone() {
        let edit = cutTwice()
        #expect(edit.cuts == [3, 5])
        #expect(edit.parts.count == 3)
        #expect(edit.kept == spans([(0, 10)]))
        #expect(edit.isUnchanged)
    }

    @Test("Removing a part takes it out, and it can come back")
    func removeAndKeep() {
        var edit = cutTwice()
        edit.toggle(part: 1)
        #expect(edit.kept == spans([(0, 3), (5, 10)]))
        #expect(edit.keptLength == 8)
        #expect(!edit.isUnchanged)
        edit.toggle(part: 1)
        #expect(edit.isUnchanged)
    }

    @Test("Cutting a removed part leaves both halves removed")
    func cutRemoved() {
        var edit = cutTwice()
        edit.toggle(part: 1)
        edit.cut(at: 4)
        #expect(edit.parts.map(\.isRemoved) == [false, true, true, false])
    }

    @Test("A time on a cut belongs to the part after it")
    func partAtTime() {
        let edit = cutTwice()
        #expect(edit.partIndex(at: 0) == 0)
        #expect(edit.partIndex(at: 2.9) == 0)
        #expect(edit.partIndex(at: 3) == 1)
        #expect(edit.partIndex(at: 10) == 2)
    }

    @Test("Cuts can't be on top of each other or outside the ends")
    func badCuts() {
        var edit = cutTwice()
        #expect(!edit.canCut(at: 3))
        #expect(!edit.canCut(at: 3.1))
        #expect(!edit.canCut(at: 0))
        #expect(!edit.canCut(at: 10))
        edit.setStart(2)
        #expect(!edit.canCut(at: 1))
    }

    @Test("You can't remove everything, with parts or with handles")
    func notEverything() {
        var edit = cutTwice()
        edit.toggle(part: 0)
        edit.toggle(part: 2)
        #expect(!edit.canToggle(part: 1))
        edit.toggle(part: 1)
        #expect(edit.kept == spans([(3, 5)]))
        // The end handle can't go into the removed first part.
        edit.setEnd(2)
        #expect(edit.kept == spans([(3, 5)]))
    }

    @Test("Handles and removed parts work together")
    func endsAndParts() {
        var edit = cutTwice()
        edit.toggle(part: 1)
        edit.setStart(1)
        edit.setEnd(9)
        #expect(edit.kept == spans([(1, 3), (5, 9)]))
    }

    @Test("Playing skips what you removed")
    func playing() {
        var edit = cutTwice()
        edit.toggle(part: 1)
        edit.setEnd(9)
        #expect(edit.nextKeptTime(from: 1) == 1)
        #expect(edit.nextKeptTime(from: 3.5) == 5)
        #expect(edit.nextKeptTime(from: 9) == nil)
    }
}
