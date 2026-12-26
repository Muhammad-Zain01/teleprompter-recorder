import Testing
@testable import TeleprompterCore

@Suite("Teleprompter scrollbar")
struct ScrollbarTests {
    private let bar = ScrollbarGeometry(track: 100, limit: 300, minimumThumb: 20)

    @Test("The thumb shows how much of the text you can see")
    func thumbSize() {
        #expect(bar.thumb == 25)
        #expect(ScrollbarGeometry(track: 100, limit: 5000, minimumThumb: 20).thumb == 20)
        #expect(ScrollbarGeometry(track: 100, limit: 0, minimumThumb: 20).thumb == 100)
    }

    @Test("The thumb goes from the top to the bottom, and no further")
    func thumbPlace() {
        #expect(bar.thumbStart(at: 0) == 0)
        #expect(bar.thumbStart(at: 150) == 37.5)
        #expect(bar.thumbStart(at: 300) == 75)
        #expect(bar.thumbStart(at: 900) == 75)
        #expect(bar.offset(forThumbStart: 37.5) == 150)
        #expect(bar.offset(forThumbStart: -10) == 0)
        #expect(bar.offset(forThumbStart: 500) == 300)
    }

    @Test("Taking the thumb keeps it under the mouse; pressing the track centres it")
    func grab() {
        #expect(bar.grab(at: 45, offset: 150) == 7.5)
        #expect(bar.grab(at: 90, offset: 150) == 12.5)
    }

    @Test("A bar with no room does nothing")
    func noRoom() {
        let empty = ScrollbarGeometry(track: 0, limit: 300, minimumThumb: 20)
        #expect(empty.thumb == 0)
        #expect(empty.offset(forThumbStart: 10) == 0)
    }
}
