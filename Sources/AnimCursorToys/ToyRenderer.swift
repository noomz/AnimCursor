import AnimCursorCore
import CoreGraphics
import Metal
import QuartzCore
import simd

/// Draws one character, or the yarn, per layer.
public final class ToyRenderer: @unchecked Sendable {
    /// Side of the square a character is drawn in, in desk units. Leaves room to stand up and wave.
    public static let boxSide = 237.5
    /// Height of the middle of that square above the feet, in desk units.
    public static let centerLift = 38.0
    /// Side of the square the yarn is drawn in.
    public static let yarnBoxSide = Yarn.radius * 3

    private static let halfWidth: Float = 1.525
    private static let format = MTLPixelFormat.bgra8Unorm

    public let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let toyPipeline: any MTLRenderPipelineState
    private let yarnPipeline: any MTLRenderPipelineState

    public init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { throw Unavailable() }
        self.device = device
        self.queue = queue
        let library = try device.makeLibrary(source: toyShaderSource, options: nil)
        func pipeline(_ fragment: String) throws -> any MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "squareVertex")
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            descriptor.colorAttachments[0].pixelFormat = Self.format
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        toyPipeline = try pipeline("toyFragment")
        yarnPipeline = try pipeline("yarnFragment")
    }

    public struct Unavailable: Error {}

    public func makeLayer() -> CAMetalLayer {
        let layer = CAMetalLayer()
        layer.device = device
        layer.pixelFormat = Self.format
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.isOpaque = false
        layer.maximumDrawableCount = 2
        return layer
    }

    public func draw(_ toy: Toy, _ pose: Pose, _ look: Look, on layer: CAMetalLayer) {
        let uniforms = Self.uniforms(toy, pose, look, pixels: layer.drawableSize.width)
        present(on: layer, toyPipeline) { $0.setFragmentBytes(uniforms, length: MemoryLayout<SIMD4<Float>>.stride * uniforms.count, index: 0) }
    }

    public func draw(_ yarn: Yarn, _ look: Look, on layer: CAMetalLayer) {
        struct Uniforms { var orientation: float3x3; var softness: Float; var pixel: Float }
        let q = simd_quatf(vector: SIMD4<Float>(yarn.orientation.vector))
        var uniforms = Uniforms(orientation: float3x3(q), softness: look == .softToy ? 1 : 0, pixel: 3 / Float(layer.drawableSize.width))
        present(on: layer, yarnPipeline) { $0.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0) }
    }

    /// Draws off screen, for the icon, the README and tests.
    public func image(_ toy: Toy, _ pose: Pose, _ look: Look, side: Int) -> CGImage? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: side, height: side, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor), let commands = queue.makeCommandBuffer() else { return nil }
        let uniforms = Self.uniforms(toy, pose, look, pixels: Double(side))
        encode(commands, texture, toyPipeline) { $0.setFragmentBytes(uniforms, length: MemoryLayout<SIMD4<Float>>.stride * uniforms.count, index: 0) }
        commands.commit()
        commands.waitUntilCompleted()

        guard commands.status == .completed, let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ), let data = context.data else { return nil }
        texture.getBytes(data, bytesPerRow: side * 4, from: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0)
        return context.makeImage()
    }

    private func present(on layer: CAMetalLayer, _ pipeline: any MTLRenderPipelineState, _ bind: (any MTLRenderCommandEncoder) -> Void) {
        guard layer.drawableSize.width >= 1, let drawable = layer.nextDrawable(), let commands = queue.makeCommandBuffer() else { return }
        encode(commands, drawable.texture, pipeline, bind)
        commands.present(drawable)
        commands.commit()
    }

    private func encode(_ commands: any MTLCommandBuffer, _ target: any MTLTexture, _ pipeline: any MTLRenderPipelineState,
                        _ bind: (any MTLRenderCommandEncoder) -> Void) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        bind(encoder)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
    }

    /// Laid out like `ToyUniforms` in the shader.
    private static func uniforms(_ toy: Toy, _ pose: Pose, _ look: Look, pixels: Double) -> [SIMD4<Float>] {
        func pack(_ v: SIMD3<Double>) -> SIMD4<Float> { SIMD4<Float>(SIMD4(v, 0)) }
        func pack(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> SIMD4<Float> { SIMD4<Float>(SIMD4(a, b, c, d)) }
        return pose.feet.map(pack) + pose.tail.map(pack) + [
            pack(pose.look),
            pack(pose.yaw, pose.bank, pose.squash, pose.low),
            pack(pose.pitch, pose.blink, pose.spin, Double(pose.eyes.rawValue)),
            pack(pose.nod.x, pose.nod.y, Double(Toy.allCases.firstIndex(of: toy)!), look == .softToy ? 1 : 0),
            [halfWidth, 2 * halfWidth / Float(pixels), Float(pose.glance.x), Float(pose.glance.y)],
        ]
    }
}
