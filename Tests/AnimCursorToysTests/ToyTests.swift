import AnimCursorCore
import AnimCursorToys
import CoreGraphics
import Foundation
import Metal
import Testing

@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil, "needs Metal"))
struct ToyTests {
    /// Compiles the shader, then checks that each character is drawn, fits its box and differs between looks.
    @Test(arguments: Toy.allCases)
    func drawsInBothLooks(toy: Toy) throws {
        let renderer = try ToyRenderer()
        let bounds = CGRect(x: 0, y: 0, width: 4000, height: 4000)
        for gesture in [nil, Mood.wave, .drag, .sleep] {
            var scene = Scene(pointer: CGPoint(x: 2000, y: 2000))
            for _ in 0..<120 { scene.update(pointer: CGPoint(x: 2000, y: 2000), clicked: false, gesture: gesture, bounds: bounds, dt: 1 / 120) }
            var pictures: [[UInt8]] = []
            for look in Look.allCases {
                let image = try #require(renderer.image(toy, Pose(scene.lead, shape: toy.shape), look, side: 160))
                let pixels = try #require(image.dataProvider?.data as Data?).map { $0 }
                let alpha = { (x: Int, y: Int) in pixels[y * 160 * 4 + x * 4 + 3] }
                #expect((0..<160 * 160).count { alpha($0 % 160, $0 / 160) == 255 } > 1500)
                #expect((0..<160).allSatisfy { alpha($0, 0) == 0 && alpha(0, $0) == 0 && alpha(159, $0) == 0 }, "\(toy) is cut off")
                pictures.append(pixels)
            }
            #expect(pictures[0] != pictures[1])
        }
    }

    @Test(arguments: Toy.allCases)
    func eyesMoveWithTheGlance(toy: Toy) throws {
        let renderer = try ToyRenderer()
        var pose = Pose(Walker(x: 0, y: 0), shape: toy.shape)
        pose.yaw = .pi / 2
        pose.blink = 0
        for look in Look.allCases {
            let pictures = try [-1.0, 1].map { side in
                pose.glance = [side, 0]
                return try #require(renderer.image(toy, pose, look, side: 160)?.dataProvider?.data as Data?)
            }
            #expect(pictures[0] != pictures[1])
        }
    }

    /// The raised paw must not leave the box while a cat washes its face.
    @Test(arguments: Toy.allCases.filter { $0.shape == .cat })
    func washingFitsTheBox(toy: Toy) throws {
        let renderer = try ToyRenderer()
        let bounds = CGRect(x: 0, y: 0, width: 4000, height: 4000)
        var scene = Scene(pointer: CGPoint(x: 2000, y: 2000))
        for frame in 1...(8 * 120) {
            scene.update(pointer: CGPoint(x: 2000, y: 2000), clicked: false, gesture: nil, bounds: bounds, dt: 1 / 120)
            guard frame > 6 * 120, frame % 30 == 0 else { continue }
            let image = try #require(renderer.image(toy, Pose(scene.lead, shape: toy.shape), .cartoon, side: 160))
            let pixels = try #require(image.dataProvider?.data as Data?).map { $0 }
            let alpha = { (x: Int, y: Int) in pixels[y * 160 * 4 + x * 4 + 3] }
            #expect((0..<160).allSatisfy { alpha($0, 0) == 0 && alpha(0, $0) == 0 && alpha(159, $0) == 0 }, "\(toy) is cut off")
        }
    }
}
