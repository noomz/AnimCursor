import AnimCursorCore
import AnimCursorToys
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draws the pictures in this repository with the same renderer the app uses.
//
//   swift run animcursor-art all                  the icon, the README picture and the example pack
//   swift run animcursor-art moods <file.png>     every character in every mood, both looks
//   swift run animcursor-art site <folder>        the pictures for the website, as PNG

let renderer = try ToyRenderer()

func save(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, image, nil)
    precondition(CGImageDestinationFinalize(file), "could not write \(path)")
}

func canvas(_ width: Int, _ height: Int, _ draw: (CGContext) -> Void) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(context)
    return context.makeImage()!
}

/// Acts out a mood for a moment, then returns the pose.
func pose(_ toy: Toy, _ mood: Mood, seconds: Double = 1.2, heading: Double = 1) -> Pose {
    let bounds = CGRect(x: 0, y: 0, width: 100_000, height: 100_000)
    var pointer = CGPoint(x: 50_000, y: 50_000)
    var scene = Scene(pointer: CGPoint(x: pointer.x - 20, y: pointer.y))
    let frames = Int(seconds * 120)
    for i in 0..<frames {
        if mood == .walk || mood == .drag { pointer.x += 2.4 * heading }
        let isPat = mood == .press && i == frames - 25
        scene.update(pointer: pointer, clicked: isPat, gesture: [.idle, .walk, .press].contains(mood) ? nil : mood, bounds: bounds, dt: 1 / 120)
    }
    return Pose(scene.lead, shape: toy.shape)
}

/// A calm pose turned to an angle. A quarter turn (.pi / 2) faces the viewer.
func portrait(_ toy: Toy, yaw: Double) -> Pose {
    var pose = pose(toy, .idle)
    pose.yaw = yaw
    pose.look.x = 0
    pose.blink = 0
    return pose
}

/// Everyone side by side: soft toys above, cartoons below.
func drawLineup() {
    let cell = 420, width = 330, side = cell * 5 / 4
    save(canvas(width * Toy.allCases.count, cell * 2) { context in
        for (row, look) in Look.allCases.enumerated() {
            for (column, toy) in Toy.allCases.enumerated() {
                let image = renderer.image(toy, portrait(toy, yaw: 1.2), look, side: side)!
                context.draw(image, in: CGRect(x: column * width - (side - width) / 2, y: (1 - row) * cell - cell / 12, width: side, height: side))
            }
        }
    }, to: "docs/characters.png")
}

/// Mochi waving on a sky tile, on Apple's 1024 px icon grid.
func drawIcon() throws {
    let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
    try? FileManager.default.removeItem(at: iconset)
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    var wave = pose(.mochi, .wave, seconds: 1.55)
    wave.yaw = 1.3
    let cat = renderer.image(.mochi, wave, .softToy, side: 1200)!
    let icon = canvas(1024, 1024) { context in
        let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
        context.addPath(tile)
        context.clip()
        let sky = CGGradient(colorsSpace: context.colorSpace, colors: [
            CGColor(srgbRed: 0.55, green: 0.80, blue: 0.98, alpha: 1), CGColor(srgbRed: 1, green: 0.80, blue: 0.86, alpha: 1),
        ] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(sky, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
        context.draw(cat, in: CGRect(x: -48, y: -150, width: 1120, height: 1120))
    }
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let pixels = size * scale
            let image = canvas(pixels, pixels) { context in
                context.interpolationQuality = .high
                context.draw(icon, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
            }
            save(image, to: iconset.appendingPathComponent("icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png").path)
        }
    }
    let tool = Process()
    tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    tool.arguments = ["-c", "icns", iconset.path, "-o", "Support/AppIcon.icns"]
    try tool.run()
    tool.waitUntilExit()
    precondition(tool.terminationStatus == 0, "iconutil failed")
}

/// A pose from a loop whose last frame leads back to the first.
func loop(_ still: Pose, _ t: Double, isWalking: Bool) -> Pose {
    var pose = still
    let a = t * 2 * .pi
    for i in pose.tail.indices { pose.tail[i].z = 0.22 * pow(Double(i) / 9, 1.5) * sin(a) }
    pose.squash = 1 + 0.012 * sin(isWalking ? a * 2 : a)
    if isWalking {
        for i in 0..<4 {
            let step = a + (i == 0 || i == 3 ? 0 : .pi)
            pose.feet[i].x += 0.14 * cos(step)
            pose.feet[i].y += 0.11 * max(0, -sin(step))
        }
    }
    return pose
}

/// A sprite pack with eight directions, for people to copy.
func drawExample() throws {
    let folder = "Examples/Snowy.animcursor", cell = 160, frames = 12, directions = 8
    let still = portrait(.snow, yaw: 0)
    var animations: [String: Any] = [:]
    for (mood, fps) in [(Mood.idle, 6), (.walk, 20)] {
        let sheet = canvas(cell * frames, cell * directions) { context in
            for view in 0..<directions {
                for frame in 0..<frames {
                    var pose = loop(still, Double(frame) / Double(frames), isWalking: mood == .walk)
                    pose.yaw = Double(view) / Double(directions) * 2 * .pi
                    // The renderer leaves room for waving. Crop to the standing cat, with the feet near the bottom.
                    let place = CGRect(x: frame * cell, y: (directions - 1 - view) * cell, width: cell, height: cell)
                    context.saveGState()
                    context.clip(to: place)
                    context.draw(renderer.image(.snow, pose, .cartoon, side: cell * 2)!,
                                 in: CGRect(x: place.midX - Double(cell) * 0.80, y: place.minY - Double(cell) * 0.40, width: Double(cell) * 1.60, height: Double(cell) * 1.60))
                    context.restoreGState()
                }
            }
        }
        save(sheet, to: "\(folder)/\(mood.rawValue).png")
        animations[mood.rawValue] = ["file": "\(mood.rawValue).png", "frames": frames, "columns": frames, "directions": directions, "fps": fps]
    }
    let manifest: [String: Any] = ["format": 1, "name": "Snowy (sprites)", "author": "AnimCursor contributors", "license": "CC0-1.0", "animations": animations]
    try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: "\(folder)/pack.json"))
}

/// Still pictures for the website, for browsers that cannot or should not show the live characters.
func drawSite(to folder: String) {
    let side = 440.0, scale = side / 176, box = ToyRenderer.boxSide * scale
    /// 176 desk units across with the feet 24 units up, like `Figure` in site/site.js.
    func draw(_ toy: Toy, _ pose: Pose, _ look: Look, _ name: String) {
        save(canvas(Int(side), Int(side)) { context in
            context.draw(renderer.image(toy, pose, look, side: Int(box.rounded()))!,
                         in: CGRect(x: (side - box) / 2, y: (24 + ToyRenderer.centerLift) * scale - box / 2, width: box, height: box))
        }, to: "\(folder)/\(name).png")
    }
    for toy in Toy.allCases {
        for look in Look.allCases { draw(toy, portrait(toy, yaw: 1.2), look, "\(toy.rawValue)-\(look == .softToy ? "soft" : "cartoon")") }
        draw(toy, pose(toy, .sleep, seconds: 4), .softToy, "\(toy.rawValue)-sleep")
    }
    for (toy, mood) in [(Toy.biscuit, Mood.walk), (.snow, .press), (.mochi, .wave), (.twinkle, .drag), (.anya, .scroll), (.puff, .dizzy)] {
        var still = pose(toy, mood, seconds: mood == .press ? 1.32 : 1.55)
        still.blink = 0
        if [.press, .scroll, .drag].contains(mood) { (still.yaw, still.look.x) = (0.9, 0) }
        draw(toy, still, .softToy, "habit-\(mood.rawValue)")
    }
}

let arguments = CommandLine.arguments.dropFirst()
switch (arguments.first, arguments.dropFirst().first) {
case ("moods", let path?):
    let cell = 220, moods = Mood.allCases
    save(canvas(cell * moods.count, cell * Toy.allCases.count * 2) { context in
        context.setFillColor(CGColor(red: 0.66, green: 0.80, blue: 0.89, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        for (row, toy) in Toy.allCases.enumerated() {
            for (line, look) in Look.allCases.enumerated() {
                for (column, mood) in moods.enumerated() {
                    let image = renderer.image(toy, pose(toy, mood, heading: line == 0 ? 1 : -1), look, side: cell)!
                    context.draw(image, in: CGRect(x: column * cell, y: context.height - (row * 2 + line + 1) * cell, width: cell, height: cell))
                }
            }
        }
    }, to: path)
case ("site", let folder?):
    drawSite(to: folder)
case ("all", nil):
    try drawIcon()
    drawLineup()
    try drawExample()
default:
    print("usage: animcursor-art all | moods <file.png> | site <folder>")
    exit(2)
}
