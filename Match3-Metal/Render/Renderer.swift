//
//  Renderer.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import CoreGraphics
import Foundation
import Metal
import QuartzCore
import simd

/// Draws a `RenderList`: a shadow pass, the scene into a multisampled linear image, bloom of whatever is brighter than the lit
/// scene, then the composite into the layer's drawable.
final class Renderer {
    private static let ShadowSize = 2048
    private static let BloomLevels = 5
    private static let BloomThreshold: Float = 1.2
    private static let FramesInFlight = 3
    /// The clear color behind everything with the plain background (sRGB).
    private static let PlainColor = SIMD3<Float>(0.42, 0.42, 0.44)

    /// The GPU everything is drawn with.
    let Device: MTLDevice
    private let Queue: MTLCommandQueue
    private let Pipelines: PipelineSet
    private var Meshes: [MeshKey: (Vertices: MTLBuffer, Indices: MTLBuffer, Count: Int)] = [:]
    private var Labels = LabelTextures()

    private var ShadowMap: MTLTexture?
    private var Color: MTLTexture?
    private var Depth: MTLTexture?
    private var Resolved: MTLTexture?
    private var Bloom: [MTLTexture] = []

    private var Arenas: [MTLBuffer?] = Array(repeating: nil, count: FramesInFlight)
    private var ArenaIndex = 0
    private var ArenaOffset = 0
    private let InFlight = DispatchSemaphore(value: FramesInFlight)

    /// Set to have the next frame's image handed back.
    var Capture: ((CGImage) -> Void)?

    /// A renderer on the system's GPU, or nil if Metal is unavailable.
    init?() {
        guard let Device = MTLCreateSystemDefaultDevice(), let Queue = Device.makeCommandQueue() else { return nil }
        do {
            Pipelines = try PipelineSet(Device: Device)
        } catch {
            print("Could not make the render pipelines: \(error)")
            return nil
        }
        self.Device = Device
        self.Queue = Queue
        ShadowMap = MakeTexture(PipelineSet.DepthFormat, Self.ShadowSize, Self.ShadowSize, Usage: [.renderTarget, .shaderRead])
    }

    // MARK: Resources

    /// A new texture for drawing into.
    ///
    /// - Parameters:
    ///   - Format: The pixel format.
    ///   - Width: The width in pixels.
    ///   - Height: The height in pixels.
    ///   - Usage: What the texture is used for.
    ///   - Samples: Samples per pixel.
    ///   - Memoryless: Whether it needs to live only during a pass.
    private func MakeTexture(_ Format: MTLPixelFormat, _ Width: Int, _ Height: Int, Usage: MTLTextureUsage,
                             Samples: Int = 1, Memoryless: Bool = false) -> MTLTexture? {
        let Description = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Format, width: Width, height: Height, mipmapped: false)
        Description.usage = Usage
        Description.storageMode = Memoryless && Device.supportsFamily(.apple1) ? .memoryless : .private
        if Samples > 1 {
            Description.textureType = .type2DMultisample
            Description.sampleCount = Samples
        }
        return Device.makeTexture(descriptor: Description)
    }

    /// Recreates the drawing textures when the view's size changes.
    ///
    /// - Parameters:
    ///   - Width: The new width in pixels.
    ///   - Height: The new height in pixels.
    private func Resize(Width: Int, Height: Int) {
        if Resolved?.width == Width && Resolved?.height == Height { return }
        Color = MakeTexture(PipelineSet.SceneFormat, Width, Height, Usage: .renderTarget, Samples: PipelineSet.Samples, Memoryless: true)
        Depth = MakeTexture(PipelineSet.DepthFormat, Width, Height, Usage: .renderTarget, Samples: PipelineSet.Samples, Memoryless: true)
        Resolved = MakeTexture(PipelineSet.SceneFormat, Width, Height, Usage: [.renderTarget, .shaderRead])
        Bloom = (1...Self.BloomLevels).compactMap { Level in
            MakeTexture(PipelineSet.SceneFormat, max(Width >> Level, 1), max(Height >> Level, 1), Usage: [.renderTarget, .shaderRead])
        }
    }

    /// The GPU buffers for a mesh, built the first time it is needed.
    ///
    /// - Parameter Key: The shape wanted.
    private func Mesh(_ Key: MeshKey) -> (Vertices: MTLBuffer, Indices: MTLBuffer, Count: Int)? {
        if let Found = Meshes[Key] { return Found }
        let Built = MeshBuilder(Key)
        guard !Built.Indices.isEmpty,
              let Vertices = Device.makeBuffer(bytes: Built.Vertices, length: Built.Vertices.count * MemoryLayout<MeshVertex>.stride),
              let Indices = Device.makeBuffer(bytes: Built.Indices, length: Built.Indices.count * MemoryLayout<UInt32>.stride)
        else { return nil }
        let Made = (Vertices, Indices, Built.Indices.count)
        Meshes[Key] = Made
        return Made
    }

    /// Copies a frame's data into this frame's buffer, returning where it went.
    ///
    /// - Parameter Items: The values to copy to the GPU.
    private func Store<Element>(_ Items: [Element]) -> (Buffer: MTLBuffer, Offset: Int)? {
        let Length = Items.count * MemoryLayout<Element>.stride
        guard Length > 0 else { return nil }
        var Offset = (ArenaOffset + 255) & ~255
        if (Arenas[ArenaIndex]?.length ?? 0) < Offset + Length {
            // The old buffer stays alive for as long as the commands that use it do.
            let Size = max((Offset + Length) * 2, 1 << 20)
            Arenas[ArenaIndex] = Device.makeBuffer(length: Size, options: .storageModeShared)
            Offset = 0
        }
        guard let Buffer = Arenas[ArenaIndex] else { return nil }
        Items.withUnsafeBytes { Bytes in
            if let Base = Bytes.baseAddress {
                Buffer.contents().advanced(by: Offset).copyMemory(from: Base, byteCount: Length)
            }
        }
        ArenaOffset = Offset + Length
        return (Buffer, Offset)
    }

    // MARK: Drawing

    /// Draws every instance of one mesh.
    ///
    /// - Parameters:
    ///   - Key: The mesh to draw.
    ///   - Instances: One entry for each copy.
    ///   - Encoder: The render pass being recorded.
    private func DrawMesh(_ Key: MeshKey, _ Instances: [MeshInstance], _ Encoder: MTLRenderCommandEncoder) {
        guard let Mesh = Mesh(Key), let Data = Store(Instances) else { return }
        Encoder.setVertexBuffer(Mesh.Vertices, offset: 0, index: 0)
        Encoder.setVertexBuffer(Data.Buffer, offset: Data.Offset, index: 1)
        Encoder.drawIndexedPrimitives(type: .triangle, indexCount: Mesh.Count, indexType: .uint32, indexBuffer: Mesh.Indices,
                                      indexBufferOffset: 0, instanceCount: Instances.count)
    }

    /// Draws one surface made for this frame.
    ///
    /// - Parameters:
    ///   - Surface: The surface to draw.
    ///   - Encoder: The render pass being recorded.
    private func DrawSurface(_ Surface: SurfaceMesh, _ Encoder: MTLRenderCommandEncoder) {
        guard let Corners = Store(Surface.Vertices), let Order = Store(Surface.Indices), let Data = Store([Surface.Instance]) else { return }
        Encoder.setVertexBuffer(Corners.Buffer, offset: Corners.Offset, index: 0)
        Encoder.setVertexBuffer(Data.Buffer, offset: Data.Offset, index: 1)
        Encoder.drawIndexedPrimitives(type: .triangle, indexCount: Surface.Indices.count, indexType: .uint32, indexBuffer: Order.Buffer,
                                      indexBufferOffset: Order.Offset, instanceCount: 1)
    }

    /// Draws a set of sprites.
    ///
    /// - Parameters:
    ///   - Sprites: The sprites to draw.
    ///   - Encoder: The render pass being recorded.
    private func DrawSprites(_ Sprites: [SpriteInstance], _ Encoder: MTLRenderCommandEncoder) {
        guard let Data = Store(Sprites) else { return }
        Encoder.setVertexBuffer(Data.Buffer, offset: Data.Offset, index: 0)
        Encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: Sprites.count)
    }

    /// Draws the ribbon batches.
    ///
    /// - Parameters:
    ///   - Batches: The ribbon batches to draw.
    ///   - Encoder: The render pass being recorded.
    private func DrawRibbons(_ Batches: [RibbonBatch], _ Encoder: MTLRenderCommandEncoder) {
        for Batch in Batches {
            guard let Data = Store(Batch.Vertices) else { continue }
            Encoder.setRenderPipelineState(Batch.Additive ? Pipelines.RibbonAdd : Pipelines.RibbonBlend)
            Encoder.setDepthStencilState(Batch.DepthTest ? Pipelines.DepthTest : Pipelines.DepthOff)
            Encoder.setVertexBuffer(Data.Buffer, offset: Data.Offset, index: 0)
            Encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: Batch.Vertices.count)
        }
    }

    /// The values every shader needs for this frame.
    ///
    /// - Parameters:
    ///   - Scene: The camera, light and background.
    ///   - Aspect: The view's width over its height.
    ///   - LightCount: How many point lights there are.
    private func Uniforms(_ Scene: SceneState, Aspect: Float, LightCount: Int) -> FrameUniforms {
        let View = simd_float4x4.LookAt(Eye: Scene.Eye, Target: Scene.Target)
        let Projection = simd_float4x4.Perspective(FovY: Scene.VerticalFieldOfView(Aspect: Aspect), Aspect: Aspect, Near: 0.1, Far: 500)
        let Sun = simd_normalize(Scene.SunDirection)
        let Reach = max(simd_distance(Scene.Eye, Scene.Target) * 0.6, 18)
        let LightView = simd_float4x4.LookAt(Eye: Scene.Target + Sun * 80, Target: Scene.Target,
                                             Up: abs(Sun.y) > 0.95 ? [0, 0, 1] : [0, 1, 0])
        let LightProjection = simd_float4x4.Orthographic(Half: Reach, Near: 1, Far: 180)
        let Ambient = SIMD3<Float>(0.75, 0.75, 0.8).Linear * Scene.AmbientEnergy
        let Glossy = Scene.Specular || Scene.Metallic
        let Right = SIMD4<Float>(View.columns.0.x, View.columns.1.x, View.columns.2.x, 0)
        let Up = SIMD4<Float>(View.columns.0.y, View.columns.1.y, View.columns.2.y, 0)
        return FrameUniforms(
            ViewProjection: Projection * View,
            LightViewProjection: LightProjection * LightView,
            CameraPosition: SIMD4(Scene.Eye, Scene.Time),
            CameraRight: Right,
            CameraUp: Up,
            SunDirection: SIMD4(Sun, 1.1),
            Ambient: SIMD4(Ambient, Glossy ? 2 : 1),
            Params: [Glossy && !Scene.DarkSides ? 1 : 0, Float(Scene.Background.rawValue), Aspect, Float(LightCount)])
    }

    /// Draws the shadow map from the sun.
    ///
    /// - Parameters:
    ///   - List: What to draw.
    ///   - Frame: The frame's shader values.
    ///   - Commands: The command buffer being recorded.
    private func DrawShadows(_ List: RenderList, _ Frame: inout FrameUniforms, _ Commands: MTLCommandBuffer) {
        let Pass = MTLRenderPassDescriptor()
        Pass.depthAttachment.texture = ShadowMap
        Pass.depthAttachment.loadAction = .clear
        Pass.depthAttachment.clearDepth = 1
        Pass.depthAttachment.storeAction = .store
        guard let Encoder = Commands.makeRenderCommandEncoder(descriptor: Pass) else { return }
        Encoder.setRenderPipelineState(Pipelines.Shadow)
        Encoder.setDepthStencilState(Pipelines.DepthWrite)
        Encoder.setDepthBias(0.001, slopeScale: 2, clamp: 0.01)
        Encoder.setVertexBytes(&Frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        for (Key, Instances) in List.Opaque {
            DrawMesh(Key, Instances, Encoder)
        }
        for (Key, Instance, WritesDepth, _) in List.Transparent where WritesDepth && Instance.Color.w > 0.5 {
            DrawMesh(Key, [Instance], Encoder)
        }
        for Item in List.Surfaces where Item.CastsShadow && !Item.Fading {
            DrawSurface(Item, Encoder)
        }
        Encoder.endEncoding()
    }

    /// Draws the background, floor, pieces and effects.
    ///
    /// - Parameters:
    ///   - List: What to draw.
    ///   - Scene: The camera, light and background.
    ///   - Frame: The frame's shader values.
    ///   - Commands: The command buffer being recorded.
    private func DrawScene(_ List: RenderList, _ Scene: SceneState, _ Frame: inout FrameUniforms, _ Commands: MTLCommandBuffer) {
        let Pass = MTLRenderPassDescriptor()
        let Plain = Self.PlainColor.Linear
        Pass.colorAttachments[0].texture = Color
        Pass.colorAttachments[0].resolveTexture = Resolved
        Pass.colorAttachments[0].loadAction = .clear
        Pass.colorAttachments[0].clearColor = MTLClearColor(red: Double(Plain.x), green: Double(Plain.y), blue: Double(Plain.z), alpha: 1)
        Pass.colorAttachments[0].storeAction = .multisampleResolve
        Pass.depthAttachment.texture = Depth
        Pass.depthAttachment.loadAction = .clear
        Pass.depthAttachment.clearDepth = 1
        Pass.depthAttachment.storeAction = .dontCare
        guard let Encoder = Commands.makeRenderCommandEncoder(descriptor: Pass) else { return }

        var Lights = Array(List.Lights.prefix(4))
        while Lights.count < 4 {
            Lights.append(PointLight(PositionRange: [0, 0, 0, 1], Color: .zero))
        }
        Encoder.setFrontFacing(.counterClockwise)
        Encoder.setVertexBytes(&Frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        Encoder.setFragmentBytes(&Frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        Encoder.setFragmentBytes(Lights, length: MemoryLayout<PointLight>.stride * Lights.count, index: 3)
        Encoder.setFragmentTexture(ShadowMap, index: 0)

        if Scene.Background != .Gray {
            Encoder.setRenderPipelineState(Pipelines.Background)
            Encoder.setDepthStencilState(Pipelines.DepthOff)
            Encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }

        Encoder.setRenderPipelineState(Pipelines.Lit)
        Encoder.setDepthStencilState(Pipelines.DepthWrite)
        Encoder.setCullMode(.back)
        for (Key, Instances) in List.Opaque {
            DrawMesh(Key, Instances, Encoder)
        }
        // The black edges are slightly bigger meshes drawn inside-out.
        Encoder.setCullMode(.front)
        for (Key, Instances) in List.Outlines {
            DrawMesh(Key, Instances, Encoder)
        }
        Encoder.setCullMode(.back)
        for (Key, Instances) in List.Shards {
            DrawMesh(Key, Instances, Encoder)
        }

        for Item in List.Surfaces where !Item.Fading {
            DrawSurface(Item, Encoder)
        }

        Encoder.setRenderPipelineState(Pipelines.Floor)
        DrawMesh(.Floor, [MeshInstance(Model: .Identity, Color: .one)], Encoder)

        // Fading pieces, farthest first; a piece's edge before its body.
        if !List.Transparent.isEmpty {
            let Eye = Scene.Eye
            let Sorted = List.Transparent.sorted { A, B in
                let DistanceA = simd_distance_squared(A.Instance.Model.Translation, Eye)
                let DistanceB = simd_distance_squared(B.Instance.Model.Translation, Eye)
                return DistanceA == DistanceB ? A.Order < B.Order : DistanceA > DistanceB
            }
            Encoder.setRenderPipelineState(Pipelines.Transparent)
            for Item in Sorted {
                Encoder.setDepthStencilState(Item.WritesDepth ? Pipelines.DepthWrite : Pipelines.DepthTest)
                // Edges are the inside-out mesh.
                Encoder.setCullMode(Item.WritesDepth ? .back : (Item.Order == 0 ? .front : .none))
                DrawMesh(Item.Key, [Item.Instance], Encoder)
            }
        }

        // Fading surfaces (a puddle on its way out).
        if List.Surfaces.contains(where: \.Fading) {
            Encoder.setRenderPipelineState(Pipelines.Transparent)
            Encoder.setDepthStencilState(Pipelines.DepthTest)
            Encoder.setCullMode(.none)
            for Item in List.Surfaces where Item.Fading {
                DrawSurface(Item, Encoder)
            }
        }

        Encoder.setDepthStencilState(Pipelines.DepthTest)
        Encoder.setCullMode(.none)
        Encoder.setRenderPipelineState(Pipelines.SpriteBlend)
        DrawSprites(List.BlendedSprites, Encoder)
        Encoder.setRenderPipelineState(Pipelines.SpriteAdd)
        DrawSprites(List.AdditiveSprites, Encoder)
        Encoder.setRenderPipelineState(Pipelines.SpriteBlend)
        DrawSprites(List.SymbolSprites, Encoder)
        // The veil filters the pieces; the Blockers' lights and the lightning are drawn over it, at full strength.
        // It covers the board at any angle, so nothing hides any part of it.
        Encoder.setDepthStencilState(Pipelines.DepthOff)
        Encoder.setRenderPipelineState(Pipelines.Veil)
        DrawMesh(.Quad, List.Veils, Encoder)
        // Multiplying cannot be seen on a board the spinning light has left dark, so there the veil also glows faintly.
        if Scene.DarkSides {
            Encoder.setRenderPipelineState(Pipelines.VeilGlow)
            DrawMesh(.Quad, List.Veils, Encoder)
        }
        Encoder.setDepthStencilState(Pipelines.DepthTest)

        Encoder.setCullMode(.back)
        Encoder.setRenderPipelineState(Pipelines.Ball)
        DrawMesh(.Sphere, List.Balls.map { Ball in
            // The sphere mesh is a piece across; a ball's scale is its width.
            var Item = Ball
            Item.Model = Ball.Model * simd_float4x4(Scale: .init(repeating: 1 / Looks.BlockSize))
            return Item
        }, Encoder)
        Encoder.setCullMode(.none)
        DrawRibbons(List.Ribbons.filter(\.DepthTest), Encoder)
        DrawRibbons(List.Ribbons.filter { !$0.DepthTest }, Encoder)

        if !List.Labels.isEmpty {
            Encoder.setRenderPipelineState(Pipelines.Label)
            Encoder.setDepthStencilState(Pipelines.DepthOff)
            let Width = Float(LabelTextures.Side) * LabelTextures.WorldPerTexel
            for Item in List.Labels {
                guard let Texture = Labels.Texture(Item.Text, Device: Device) else { continue }
                Encoder.setFragmentTexture(Texture, index: 0)
                DrawSprites([SpriteInstance(PositionSize: SIMD4(Item.Position, Width), Color: .one, Params: .zero)], Encoder)
            }
        }
        Encoder.endEncoding()
    }

    /// Runs one full-screen drawing pass into `Target`.
    ///
    /// - Parameters:
    ///   - Commands: The command buffer being recorded.
    ///   - Target: The texture to draw into.
    ///   - Load: What to do with its old contents.
    ///   - Body: Records the drawing.
    private func ScreenPass(_ Commands: MTLCommandBuffer, Into Target: MTLTexture, Load: MTLLoadAction,
                            _ Body: (MTLRenderCommandEncoder) -> Void) {
        let Pass = MTLRenderPassDescriptor()
        Pass.colorAttachments[0].texture = Target
        Pass.colorAttachments[0].loadAction = Load
        Pass.colorAttachments[0].storeAction = .store
        guard let Encoder = Commands.makeRenderCommandEncoder(descriptor: Pass) else { return }
        Body(Encoder)
        Encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        Encoder.endEncoding()
    }

    /// Blurs the bright parts of the scene into the bloom textures.
    ///
    /// - Parameter Commands: The command buffer being recorded.
    private func DrawBloom(_ Commands: MTLCommandBuffer) {
        var Source = Resolved
        for (Level, Target) in Bloom.enumerated() {
            ScreenPass(Commands, Into: Target, Load: .dontCare) { Encoder in
                var Threshold = Level == 0 ? Self.BloomThreshold : 0
                Encoder.setRenderPipelineState(Pipelines.BloomDown)
                Encoder.setFragmentTexture(Source, index: 0)
                Encoder.setFragmentBytes(&Threshold, length: MemoryLayout<Float>.stride, index: 0)
            }
            Source = Target
        }
        for Level in Bloom.indices.dropLast().reversed() {
            ScreenPass(Commands, Into: Bloom[Level], Load: .load) { Encoder in
                Encoder.setRenderPipelineState(Pipelines.BloomUp)
                Encoder.setFragmentTexture(Bloom[Level + 1], index: 0)
            }
        }
    }

    /// Draws one frame into the layer.
    ///
    /// - Parameters:
    ///   - List: What to draw.
    ///   - Scene: The camera, light and background.
    ///   - Layer: The layer to show it in.
    func Draw(_ List: RenderList, Scene: SceneState, Into Layer: CAMetalLayer) {
        let Width = Int(Layer.drawableSize.width)
        let Height = Int(Layer.drawableSize.height)
        guard Width > 0, Height > 0 else { return }
        InFlight.wait()
        Resize(Width: Width, Height: Height)
        guard let Drawable = Layer.nextDrawable(), let Commands = Queue.makeCommandBuffer() else {
            InFlight.signal()
            return
        }
        ArenaIndex = (ArenaIndex + 1) % Self.FramesInFlight
        ArenaOffset = 0
        var Frame = Uniforms(Scene, Aspect: Float(Width) / Float(Height), LightCount: min(List.Lights.count, 4))
        DrawShadows(List, &Frame, Commands)
        DrawScene(List, Scene, &Frame, Commands)
        DrawBloom(Commands)
        ScreenPass(Commands, Into: Drawable.texture, Load: .dontCare) { Encoder in
            Encoder.setRenderPipelineState(Pipelines.Composite)
            Encoder.setFragmentTexture(Resolved, index: 0)
            Encoder.setFragmentTexture(Bloom.first, index: 1)
        }
        if let Handler = Capture {
            Capture = nil
            CopyImage(Drawable.texture, Commands, Handler)
        }
        Commands.present(Drawable)
        let Done = InFlight
        Commands.addCompletedHandler { _ in Done.signal() }
        Commands.commit()
    }

    /// Copies the finished picture back and hands it to `Handler`.
    ///
    /// - Parameters:
    ///   - Source: The texture to copy.
    ///   - Commands: The command buffer being recorded.
    ///   - Handler: Receives the image.
    private func CopyImage(_ Source: MTLTexture, _ Commands: MTLCommandBuffer, _ Handler: @escaping (CGImage) -> Void) {
        let Width = Source.width
        let Height = Source.height
        let RowBytes = Width * 4
        guard let Buffer = Device.makeBuffer(length: RowBytes * Height, options: .storageModeShared),
              let Blit = Commands.makeBlitCommandEncoder() else { return }
        Blit.copy(from: Source, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                  sourceSize: MTLSize(width: Width, height: Height, depth: 1), to: Buffer, destinationOffset: 0,
                  destinationBytesPerRow: RowBytes, destinationBytesPerImage: RowBytes * Height)
        Blit.endEncoding()
        Commands.DeliverImage(Buffer, Width: Width, Height: Height, Handler)
    }
}

extension MTLCommandBuffer {
    /// Hands the pixels of a BGRA buffer to `Handler` as an image, on the main actor, once these commands have run.
    ///
    /// - Parameters:
    ///   - Buffer: The copied pixels.
    ///   - Width: The width in pixels.
    ///   - Height: The height in pixels.
    ///   - Handler: Receives the image.
    fileprivate func DeliverImage(_ Buffer: MTLBuffer, Width: Int, Height: Int,
                                                    _ Handler: @escaping (CGImage) -> Void) {
        let Box = CaptureBox(Buffer: Buffer, Width: Width, Height: Height, Handler: Handler)
        addCompletedHandler { _ in
            Task { @MainActor in Box.Deliver() }
        }
    }
}

/// Carries a captured frame from the GPU's completion thread to the main actor.
final class CaptureBox: @unchecked Sendable {
    private let Buffer: MTLBuffer
    private let Width: Int
    private let Height: Int
    private let Handler: (CGImage) -> Void

    /// A pending copy of a picture of this size.
    ///
    /// - Parameters:
    ///   - Buffer: The copied pixels.
    ///   - Width: The width in pixels.
    ///   - Height: The height in pixels.
    ///   - Handler: Receives the image.
    init(Buffer: MTLBuffer, Width: Int, Height: Int, Handler: @escaping (CGImage) -> Void) {
        self.Buffer = Buffer
        self.Width = Width
        self.Height = Height
        self.Handler = Handler
    }

    /// Turns the copied bytes into an image and passes it on.
    func Deliver() {
        let Data = Foundation.Data(bytes: Buffer.contents(), count: Width * Height * 4)
        let Info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let Space = CGColorSpace(name: CGColorSpace.sRGB), let Provider = CGDataProvider(data: Data as CFData),
              let Image = CGImage(width: Width, height: Height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Width * 4,
                                  space: Space, bitmapInfo: Info, provider: Provider, decode: nil, shouldInterpolate: false,
                                  intent: .defaultIntent) else { return }
        Handler(Image)
    }
}
