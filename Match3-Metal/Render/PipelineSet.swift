//
//  PipelineSet.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import Metal

/// Every render pipeline and depth state, made once.
struct PipelineSet {
    /// The format the scene is drawn in, with room for brighter than white.
    static let SceneFormat = MTLPixelFormat.rgba16Float
    /// The format of depth and shadow textures.
    static let DepthFormat = MTLPixelFormat.depth32Float
    /// The format shown on screen.
    static let OutputFormat = MTLPixelFormat.bgra8Unorm_srgb
    /// Samples per pixel for smooth edges.
    static let Samples = 4

    enum Blend {
        case None, Alpha, Premultiplied, Additive, Multiply, Sum
    }

    enum PipelineError: Error {
        case MissingLibrary, MissingFunction(String)
    }

    /// The states that draw solid and see-through meshes, floor, lights, veil and shadows.
    let Lit, Transparent, Floor, Ball, Veil, VeilGlow, Shadow: MTLRenderPipelineState
    /// The states that draw sprites, ribbons, labels and the background.
    let SpriteBlend, SpriteAdd, RibbonBlend, RibbonAdd, Label, Background: MTLRenderPipelineState
    /// The states for the bloom passes and the final image.
    let BloomDown, BloomUp, Composite: MTLRenderPipelineState
    /// The depth states: test and write, test only, and neither.
    let DepthWrite, DepthTest, DepthOff: MTLDepthStencilState

    /// Builds every pipeline from the app's shader library.
    ///
    /// - Parameter Device: The GPU to build for.
    init(Device: MTLDevice) throws {
        guard let Library = Device.makeDefaultLibrary() else { throw PipelineError.MissingLibrary }

        /// The shader function called `Name`.
        ///
        /// - Parameter Name: The shader function's name.
        func Function(_ Name: String) throws -> MTLFunction {
            guard let Found = Library.makeFunction(name: Name) else { throw PipelineError.MissingFunction(Name) }
            return Found
        }

        /// Builds one render pipeline.
        ///
        /// - Parameters:
        ///   - Vertex: The vertex shader's name.
        ///   - Fragment: The fragment shader's name, or nil to write depth only.
        ///   - Blend: How colors combine with what is there.
        ///   - Format: The color format drawn into.
        ///   - Depth: Whether there is a depth buffer.
        ///   - Samples: Samples per pixel.
        func Make(_ Vertex: String, _ Fragment: String?, Blend: Blend = .None, Format: MTLPixelFormat = PipelineSet.SceneFormat,
                  Depth: MTLPixelFormat = PipelineSet.DepthFormat, Samples: Int = PipelineSet.Samples) throws -> MTLRenderPipelineState {
            let Description = MTLRenderPipelineDescriptor()
            Description.vertexFunction = try Function(Vertex)
            Description.fragmentFunction = try Fragment.map { try Function($0) }
            Description.depthAttachmentPixelFormat = Depth
            Description.rasterSampleCount = Samples
            if let Target = Description.colorAttachments[0], Fragment != nil {
                Target.pixelFormat = Format
                if Blend != .None {
                    Target.isBlendingEnabled = true
                    let Factors: (MTLBlendFactor, MTLBlendFactor) = switch Blend {
                    case .None, .Alpha: (.sourceAlpha, .oneMinusSourceAlpha)
                    case .Premultiplied: (.one, .oneMinusSourceAlpha)
                    case .Additive: (.sourceAlpha, .one)
                    case .Multiply: (.destinationColor, .zero)
                    case .Sum: (.one, .one)
                    }
                    Target.sourceRGBBlendFactor = Factors.0
                    Target.destinationRGBBlendFactor = Factors.1
                    Target.sourceAlphaBlendFactor = .zero
                    Target.destinationAlphaBlendFactor = .one
                }
            }
            return try Device.makeRenderPipelineState(descriptor: Description)
        }

        Lit = try Make("MeshVertexShader", "LitFragmentShader")
        Transparent = try Make("MeshVertexShader", "LitFragmentShader", Blend: .Alpha)
        Floor = try Make("MeshVertexShader", "FloorFragmentShader", Blend: .Alpha)
        Ball = try Make("MeshVertexShader", "BallFragmentShader", Blend: .Alpha)
        Veil = try Make("MeshVertexShader", "VeilFragmentShader", Blend: .Multiply)
        VeilGlow = try Make("MeshVertexShader", "VeilGlowFragmentShader", Blend: .Sum)
        Shadow = try Make("ShadowVertexShader", nil, Samples: 1)
        SpriteBlend = try Make("SpriteVertexShader", "SpriteFragmentShader", Blend: .Alpha)
        SpriteAdd = try Make("SpriteVertexShader", "SpriteFragmentShader", Blend: .Additive)
        RibbonBlend = try Make("RibbonVertexShader", "RibbonFragmentShader", Blend: .Alpha)
        RibbonAdd = try Make("RibbonVertexShader", "RibbonFragmentShader", Blend: .Additive)
        Label = try Make("SpriteVertexShader", "LabelFragmentShader", Blend: .Premultiplied)
        Background = try Make("ScreenVertexShader", "BackgroundFragmentShader")
        BloomDown = try Make("ScreenVertexShader", "BloomDownFragmentShader", Depth: .invalid, Samples: 1)
        BloomUp = try Make("ScreenVertexShader", "BloomUpFragmentShader", Blend: .Sum, Depth: .invalid, Samples: 1)
        Composite = try Make("ScreenVertexShader", "CompositeFragmentShader", Format: PipelineSet.OutputFormat, Depth: .invalid, Samples: 1)

        /// Builds one depth and stencil state.
        ///
        /// - Parameters:
        ///   - Compare: The depth test.
        ///   - Writes: Whether passing pixels write their depth.
        func State(_ Compare: MTLCompareFunction, _ Writes: Bool) throws -> MTLDepthStencilState {
            let Description = MTLDepthStencilDescriptor()
            Description.depthCompareFunction = Compare
            Description.isDepthWriteEnabled = Writes
            guard let Made = Device.makeDepthStencilState(descriptor: Description) else { throw PipelineError.MissingLibrary }
            return Made
        }

        DepthWrite = try State(.lessEqual, true)
        DepthTest = try State(.lessEqual, false)
        DepthOff = try State(.always, false)
    }
}
