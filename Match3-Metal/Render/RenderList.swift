//
//  RenderList.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import simd

/// One drawn mesh. The layout matches `Instance` in `Shaders.metal`.
struct MeshInstance {
    /// The mesh-to-world transform.
    var Model: simd_float4x4
    /// Linear color and opacity.
    var Color: SIMD4<Float>
    /// Roughness, metallic, specular, clear coat.
    var Surface: SIMD4<Float> = [0.45, 0, 0.5, 0]
    /// Linear emitted light (rgb); w: the symbol to paint (see `Looks.Draw`), 0 for none.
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
    /// x: the falloff (see `SpriteFalloff`); y: which symbol; z and w: how far to move right and up across the screen.
    var Params: SIMD4<Float>
}

enum SpriteFalloff: Float {
    case Glow, Smoke, Flame, Symbol
}

/// The layout matches `RibbonVertex` in `Shaders.metal`.
struct RibbonVertex {
    /// The vertex position in the world.
    var Position: SIMD4<Float>
    /// Its color.
    var Color: SIMD4<Float>
}

/// Triangle strips drawn as light.
struct RibbonBatch {
    /// The triangles of the ribbons in this batch.
    var Vertices: [RibbonVertex] = []
    /// Whether the colors add to what is behind rather than cover it.
    var Additive = true
    /// Whether the ribbons hide behind solid things.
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
    /// Where the middle of the label goes.
    var Position: SIMD3<Float>
    /// What it says.
    var Text: String
}

/// A mesh made afresh for this frame, already in world space: a stream of liquid or a puddle.
struct SurfaceMesh {
    /// The corners, with their normals.
    var Vertices: [MeshVertex]
    /// Three indices for each triangle.
    var Indices: [UInt32]
    /// The color and finish (its model matrix is the identity).
    var Instance: MeshInstance
    /// Whether it is see-through (and so drawn with the fading pieces) rather than solid.
    var Fading = false
    /// Whether it throws a shadow.
    var CastsShadow = true
}

/// Everything there is to draw in one frame.
struct RenderList {
    /// Solid meshes, grouped by shape.
    var Opaque: [MeshKey: [MeshInstance]] = [:]
    /// Black edges: meshes drawn inside-out.
    var Outlines: [MeshKey: [MeshInstance]] = [:]
    /// See-through meshes, drawn back to front; `WritesDepth` keeps a fading piece from flickering.
    var Transparent: [(Key: MeshKey, Instance: MeshInstance, WritesDepth: Bool, Order: Int)] = []
    /// Surfaces made for this frame alone.
    var Surfaces: [SurfaceMesh] = []
    /// Fragments of shattered pieces, grouped by shape.
    var Shards: [MeshKey: [MeshInstance]] = [:]
    /// Balls of light (the Blockers), drawn as spheres shaded by how squarely their surface faces the camera.
    var Balls: [MeshInstance] = []
    /// Sprites that add light.
    var AdditiveSprites: [SpriteInstance] = []
    /// Sprites that cover what is behind.
    var BlendedSprites: [SpriteInstance] = []
    /// The symbols of pieces with no faces to paint them on, drawn over the glows.
    var SymbolSprites: [SpriteInstance] = []
    /// Lightning and other ribbons.
    var Ribbons: [RibbonBatch] = []
    /// Veil sheets.
    var Veils: [MeshInstance] = []
    /// Countdown numbers.
    var Labels: [LabelInstance] = []
    /// Point lights.
    var Lights: [PointLight] = []

    /// Adds a solid instance of a mesh.
    ///
    /// - Parameters:
    ///   - Key: The mesh to draw.
    ///   - Instance: Where and how to draw it.
    mutating func AddOpaque(_ Key: MeshKey, _ Instance: MeshInstance) {
        Opaque[Key, default: []].append(Instance)
    }

    /// Adds the black outline of a mesh.
    ///
    /// - Parameters:
    ///   - Key: The mesh to draw.
    ///   - Model: Where to draw it.
    mutating func AddOutline(_ Key: MeshKey, _ Model: simd_float4x4) {
        // A pattern of -1 draws flat black: an edge takes no light and reflects nothing.
        Outlines[Key, default: []].append(MeshInstance(Model: Model, Color: [0, 0, 0, 1], Pattern: [-1, 0, 0, 0]))
    }
}
