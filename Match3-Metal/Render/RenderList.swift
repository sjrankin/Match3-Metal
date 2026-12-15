import simd

/// One drawn mesh. The layout matches `Instance` in `Shaders.metal`.
struct MeshInstance {
    var Model: simd_float4x4
    /// Linear color and opacity.
    var Color: SIMD4<Float>
    /// Roughness, metallic, specular, clear coat.
    var Surface: SIMD4<Float> = [0.45, 0, 0.5, 0]
    /// Linear emitted light (rgb).
    var Emission: SIMD4<Float> = .zero
    /// Pattern (see `HintPattern`), and its three numbers.
    var Pattern: SIMD4<Float> = .zero
}

/// The idle hint's patterns; the raw values are used by the shader.
enum HintPattern: Float {
    case None, Stripes, Drum, Checker3D, FaceChecker
}

/// A camera-facing soft disc. The layout matches `Sprite` in `Shaders.metal`.
struct SpriteInstance {
    /// Position (xyz) and width (w).
    var PositionSize: SIMD4<Float>
    /// Linear color and opacity.
    var Color: SIMD4<Float>
    /// x: the falloff (see `SpriteFalloff`).
    var Params: SIMD4<Float>
}

enum SpriteFalloff: Float {
    case Glow, Smoke, Flame
}

/// The layout matches `RibbonVertex` in `Shaders.metal`.
struct RibbonVertex {
    var Position: SIMD4<Float>
    var Color: SIMD4<Float>
}

/// Triangle strips drawn as light.
struct RibbonBatch {
    var Vertices: [RibbonVertex] = []
    var Additive = true
    var DepthTest = false
}

struct PointLight {
    /// Position (xyz) and range (w).
    var PositionRange: SIMD4<Float>
    /// Linear color times energy.
    var Color: SIMD4<Float>
}

/// A number drawn over a piece.
struct LabelInstance {
    var Position: SIMD3<Float>
    var Text: String
}

/// Everything there is to draw in one frame.
struct RenderList {
    var Opaque: [MeshKey: [MeshInstance]] = [:]
    /// Black edges: meshes drawn inside-out.
    var Outlines: [MeshKey: [MeshInstance]] = [:]
    /// See-through meshes, drawn back to front; `WritesDepth` keeps a fading piece from flickering.
    var Transparent: [(Key: MeshKey, Instance: MeshInstance, WritesDepth: Bool, Order: Int)] = []
    var Shards: [MeshKey: [MeshInstance]] = [:]
    /// Balls of light (the Blockers), drawn as spheres shaded by how squarely their surface faces the camera.
    var Balls: [MeshInstance] = []
    var AdditiveSprites: [SpriteInstance] = []
    var BlendedSprites: [SpriteInstance] = []
    var Ribbons: [RibbonBatch] = []
    var Veils: [MeshInstance] = []
    var Labels: [LabelInstance] = []
    var Lights: [PointLight] = []

    mutating func AddOpaque(_ Key: MeshKey, _ Instance: MeshInstance) {
        Opaque[Key, default: []].append(Instance)
    }

    mutating func AddOutline(_ Key: MeshKey, _ Model: simd_float4x4) {
        // A pattern of -1 draws flat black: an edge takes no light and reflects nothing.
        Outlines[Key, default: []].append(MeshInstance(Model: Model, Color: [0, 0, 0, 1], Pattern: [-1, 0, 0, 0]))
    }
}
