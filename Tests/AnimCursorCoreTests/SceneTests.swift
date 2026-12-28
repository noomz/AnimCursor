import CoreGraphics
import Testing
@testable import AnimCursorCore

private let screen = CGRect(x: 0, y: 0, width: 1500, height: 900)

private extension Scene {
    mutating func run(_ seconds: Double, pointer: CGPoint, gesture: Mood? = nil) {
        for _ in 0..<Int((seconds * 120).rounded()) { update(pointer: pointer, clicked: false, gesture: gesture, bounds: screen, dt: 1 / 120) }
    }
}

/// Whether the drawn body sits on top of a point. A little smaller than the area the walker keeps clear.
private func covers(_ walker: Walker, _ point: CGPoint) -> Bool {
    let dx = Double(point.x) - walker.x, dy = Double(point.y) - (walker.y - 58)
    return hypot(dx / 60, dy / 66) < 1
}

@Suite struct SceneTests {
    @Test func followsThePointerWithoutReachingIt() {
        var scene = Scene(pointer: CGPoint(x: 300, y: 400))
        scene.run(3, pointer: CGPoint(x: 1100, y: 500))
        #expect(abs(scene.lead.x - 1100) < 140)
        #expect(scene.lead.speed < 5)
    }

    @Test(arguments: [
        CGPoint(x: 750, y: 450), CGPoint(x: 0, y: 450), CGPoint(x: 1499, y: 450), CGPoint(x: 750, y: 0), CGPoint(x: 750, y: 899),
        CGPoint(x: 0, y: 0), CGPoint(x: 1499, y: 0), CGPoint(x: 0, y: 899), CGPoint(x: 1499, y: 899), CGPoint(x: 60, y: 450), CGPoint(x: 1440, y: 200),
    ])
    func nobodyCoversTheClickPoint(point: CGPoint) {
        for start in [CGPoint(x: 100, y: 450), CGPoint(x: 1400, y: 450), point] {
            var scene = Scene(pointer: start)
            scene.hasFriend = true
            scene.run(6, pointer: point)
            #expect(!covers(scene.lead, point), "lead at \(scene.lead.x), \(scene.lead.y)")
            #expect(!covers(scene.friend!, point), "friend at \(scene.friend!.x), \(scene.friend!.y)")
            #expect(screen.contains(CGPoint(x: scene.lead.x, y: scene.lead.y)))
        }
    }

    /// Rules that disagree, or a turn that changes its mind, show up as endless shaking.
    @Test func everyoneSettlesWhenThePointerStops() {
        let stops = [CGPoint(x: 750, y: 450), CGPoint(x: 30, y: 450), CGPoint(x: 1470, y: 450), CGPoint(x: 750, y: 20),
                     CGPoint(x: 750, y: 880), CGPoint(x: 1470, y: 20), CGPoint(x: 30, y: 880)]
        for stop in stops {
            for angle in stride(from: 0.0, to: 2 * .pi, by: .pi / 12) {
                for reach in [60.0, 150, 400, 900] {
                    let start = CGPoint(x: min(max(stop.x - cos(angle) * reach, 0), 1500), y: min(max(stop.y - sin(angle) * reach, 0), 900))
                    var scene = Scene(pointer: start)
                    scene.hasFriend = true
                    scene.run(1, pointer: start)
                    for i in 1...72 {
                        let t = Double(i) / 72
                        scene.run(1.0 / 120, pointer: CGPoint(x: start.x + (stop.x - start.x) * t, y: start.y + (stop.y - start.y) * t))
                    }
                    scene.run(4, pointer: stop)
                    var restlessness = 0.0
                    for _ in 0..<240 {
                        let before = [scene.lead, scene.friend!]
                        scene.run(1.0 / 120, pointer: stop)
                        for (old, new) in zip(before, [scene.lead, scene.friend!]) {
                            restlessness += hypot(new.x - old.x, new.y - old.y) + 20 * abs(new.yaw - old.yaw)
                        }
                    }
                    #expect(restlessness < 3, "stopped at \(stop) coming from \(start)")
                }
            }
        }
    }

    @Test func turnsPastTheViewerWhenReversing() {
        var scene = Scene(pointer: CGPoint(x: 300, y: 400))
        for i in 0..<120 { scene.update(pointer: CGPoint(x: 300 + Double(i) * 5, y: 440), clicked: false, gesture: nil, bounds: screen, dt: 1 / 120) }
        var sawFace = false, sawBack = false
        for i in 0..<120 {
            scene.update(pointer: CGPoint(x: 900 - Double(i) * 7, y: 440), clicked: false, gesture: nil, bounds: screen, dt: 1 / 120)
            sawFace = sawFace || sin(scene.lead.yaw) > 0.9
            sawBack = sawBack || sin(scene.lead.yaw) < -0.9
        }
        #expect(sawFace)
        #expect(!sawBack)
    }

    @Test func movesTheSameAtAnyRefreshRate() {
        let ends = [60.0, 120].map { hz in
            var scene = Scene(pointer: CGPoint(x: 300, y: 400))
            for _ in 0..<Int(hz) { scene.update(pointer: CGPoint(x: 1100, y: 400), clicked: false, gesture: nil, bounds: screen, dt: 1 / hz) }
            return scene.lead.x
        }
        #expect(abs(ends[0] - ends[1]) < 10)
    }

    @Test func sleepingAndWavingStayPut() {
        for mood in [Mood.sleep, .wave, .dizzy] {
            var scene = Scene(pointer: CGPoint(x: 700, y: 400))
            scene.run(2, pointer: CGPoint(x: 700, y: 400))
            let x = scene.lead.x
            scene.run(1, pointer: CGPoint(x: 1000, y: 400), gesture: mood)
            #expect(scene.lead.x == x)
        }
    }

    @Test func washesAfterARestAndStopsOnMove() {
        var scene = Scene(pointer: CGPoint(x: 700, y: 400))
        scene.run(7, pointer: CGPoint(x: 700, y: 400))
        #expect(scene.lead.blend.wash > 0.9)
        scene.run(1, pointer: CGPoint(x: 1200, y: 400))
        #expect(scene.lead.blend.wash < 0.1)
    }

    @Test func leavesPawPrintsOnlyWhileWalking() {
        var scene = Scene(pointer: CGPoint(x: 300, y: 400))
        var trail = PawTrail(), prints = 0
        scene.run(2, pointer: CGPoint(x: 300, y: 400))
        for _ in 0..<240 {
            scene.run(1.0 / 120, pointer: CGPoint(x: 1100, y: 400))
            if let print = trail.follow(scene.lead) {
                prints += 1
                #expect(print.position.x < scene.lead.x)
            }
        }
        #expect(prints > 8)
        scene.run(2, pointer: CGPoint(x: 1100, y: 400))
        _ = trail.follow(scene.lead)
        var extra = 0
        for _ in 0..<120 {
            scene.run(1.0 / 120, pointer: CGPoint(x: 1100, y: 400))
            if trail.follow(scene.lead) != nil { extra += 1 }
        }
        #expect(extra == 0)
    }

    @Test func friendsKeepSomeDistance() {
        var scene = Scene(pointer: CGPoint(x: 700, y: 400))
        scene.hasFriend = true
        scene.run(4, pointer: CGPoint(x: 700, y: 400))
        #expect(hypot(scene.friend!.x - scene.lead.x, scene.friend!.y - scene.lead.y) > 55)
    }

    @Test func yarnIsChasedStaysOnScreenAndIsPutAway() {
        var scene = Scene(pointer: CGPoint(x: 200, y: 400))
        scene.hasFriend = true
        scene.throwYarn(in: screen)
        var pats = 0, wasPatting = false
        for _ in 0..<(120 * 30) {
            scene.update(pointer: CGPoint(x: 200, y: 100), clicked: false, gesture: nil, bounds: screen, dt: 1 / 120)
            #expect(screen.contains(CGPoint(x: scene.yarn!.x, y: scene.yarn!.y)))
            if scene.lead.isPatting, !wasPatting { pats += 1 }
            wasPatting = scene.lead.isPatting
        }
        #expect(pats > 3)
        #expect(scene.yarn!.thread.count > 10)
        scene.run(Scene.playTime, pointer: CGPoint(x: 200, y: 100))
        #expect(scene.yarn == nil)
    }

    @Test func changingSizeKeepsEveryoneInPlace() {
        var scene = Scene(pointer: CGPoint(x: 700, y: 400))
        let before = scene.lead.x
        scene.rescale(by: 0.5)
        #expect(scene.lead.x == before * 0.5)
    }
}
