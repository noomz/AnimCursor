import CoreGraphics
import Testing
@testable import AnimCursorCore

/// Feeds a Behavior at 60 Hz.
private struct Hand {
    var behavior = Behavior()
    var time = 0.0
    var position = CGPoint(x: 500, y: 500)

    init() { behavior.update(PointerSample(time: 0, position: position)) }

    mutating func tick(dx: Double = 0, down: Bool = false, click: Bool = false, right: Bool = false, scroll: Bool = false, key: Bool = false) {
        time += 1.0 / 60
        position.x += dx
        behavior.update(PointerSample(time: time, position: position, isDown: down, clicked: click, rightClicked: right, scrolled: scroll, typed: key))
    }

    mutating func wait(_ seconds: Double) { for _ in 0..<Int(seconds * 60) { tick() } }
}

@Suite struct BehaviorTests {
    @Test func movingAloneIsNotAGesture() {
        var hand = Hand()
        for _ in 0..<20 { hand.tick(dx: 5) }
        #expect(hand.behavior.gesture == nil)
    }

    @Test func clickPressesAndRightClickWaves() {
        var hand = Hand()
        hand.tick(down: true, click: true)
        #expect(hand.behavior.gesture == .press)
        hand.wait(1)
        #expect(hand.behavior.gesture == nil)
        hand.tick(right: true)
        #expect(hand.behavior.gesture == .wave)
        hand.wait(2)
        #expect(hand.behavior.gesture == nil)
    }

    @Test func pullingOrHoldingTheButtonDrags() {
        var pull = Hand()
        pull.tick(down: true, click: true)
        for _ in 0..<5 { pull.tick(dx: 4, down: true) }
        #expect(pull.behavior.gesture == .drag)
        pull.wait(1)
        #expect(pull.behavior.gesture == nil)

        var hold = Hand()
        hold.tick(down: true, click: true)
        for _ in 0..<40 { hold.tick(down: true) }
        #expect(hold.behavior.gesture == .drag)
    }

    @Test func scrollingShowsScroll() {
        var hand = Hand()
        hand.tick(scroll: true)
        #expect(hand.behavior.gesture == .scroll)
        hand.wait(1)
        #expect(hand.behavior.gesture == nil)
    }

    @Test func sleepsWhenLeftAloneAndWakesOnMove() {
        var hand = Hand()
        hand.wait(29)
        #expect(hand.behavior.gesture == nil)
        hand.wait(2)
        #expect(hand.behavior.gesture == .sleep)
        hand.tick(dx: 1)
        #expect(hand.behavior.gesture == nil)
    }

    @Test func typingWakesAndHoldsOffSleep() {
        var hand = Hand()
        hand.wait(31)
        #expect(hand.behavior.gesture == .sleep)
        hand.tick(key: true)
        #expect(hand.behavior.gesture == nil)
        hand.wait(29)
        hand.tick(key: true)
        hand.wait(29)
        #expect(hand.behavior.gesture == nil)
        hand.wait(2)
        #expect(hand.behavior.gesture == .sleep)
    }

    @Test func theFirstKeyCounts() {
        var behavior = Behavior()
        behavior.update(PointerSample(time: 5, position: .zero, typed: true))
        #expect(behavior.isTyping)
    }

    @Test func forgetsTypingWhenAsked() {
        var hand = Hand()
        hand.tick(key: true)
        hand.behavior.forgetTyping()
        #expect(!hand.behavior.isTyping)
        hand.tick()
        #expect(!hand.behavior.isTyping)
    }

    @Test func typingEndsSoonAfterTheLastKey() {
        var hand = Hand()
        hand.tick(dx: 5)
        #expect(!hand.behavior.isTyping)
        for _ in 0..<3 {
            hand.tick(key: true)
            hand.wait(1.5)
            #expect(hand.behavior.isTyping)
        }
        hand.wait(1)
        #expect(!hand.behavior.isTyping)
    }

    @Test func remembersWhereThePointerWasAtTheLastKey() {
        var hand = Hand()
        hand.tick(key: true)
        for _ in 0..<20 { hand.tick(dx: 30) }
        #expect(hand.behavior.isTyping)
        #expect(hand.behavior.typingPosition == CGPoint(x: 500, y: 500))
        hand.tick(key: true)
        #expect(hand.behavior.typingPosition == CGPoint(x: 1100, y: 500))
    }

    @Test func shakingMakesDizzyButSweepingDoesNot() {
        var hand = Hand()
        for i in 0..<60 { hand.tick(dx: (i / 6) % 2 == 0 ? 30 : -30) }
        #expect(hand.behavior.gesture == .dizzy)

        var calm = Hand()
        for i in 0..<240 { calm.tick(dx: (i / 40) % 2 == 0 ? 12 : -12) }
        #expect(calm.behavior.gesture == nil)
    }
}
