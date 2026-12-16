//
//  Looks.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// How pieces look: the shape, the colors (with the Malicious color switches), the finish, and the drawing of one piece. One instance
/// is shared by everything that draws a piece.
final class Looks {
    /// The distance between cell centers, and the size of a piece within its cell.
    static let Pitch: Float = 1
    /// The width of a piece within its cell.
    static let BlockSize: Float = 0.92
    /// How much larger than the piece its black edge is drawn.
    static let OutlineScale: Float = 1.05
    private static let GlowHaloSize: Float = 2.1
    private static let GlowCoreSize: Float = 0.7
    /// A bridge's width as a fraction of a piece's.
    private static let BridgeFraction: Float = 0.99
    private static let GlowBridgeSteps = 3
    private static let MatteRoughness: Float = 0.45
    private static let SpecularRoughness: Float = 0.14
    private static let MetalRoughness: Float = 0.26
    /// How much of the hue a faded piece keeps.
    private static let FadedKeep: Float = 0.15

    /// sRGB.
    static let Palette: [SIMD3<Float>] = [
        [0.90, 0.20, 0.20], [0.20, 0.72, 0.30], [0.20, 0.42, 0.95], [0.10, 0.80, 0.85],
        [0.95, 0.85, 0.20], [0.85, 0.30, 0.80], [0.55, 0.35, 0.20], [0.95, 0.55, 0.15],
    ]

    /// The shape pieces are drawn with.
    var CurrentShape = BlockShape.Cube
    /// Whether pieces have shiny highlights.
    var SpecularEnabled = false
    /// Whether pieces look metallic.
    var MetallicEnabled = false
    /// Malicious: whether the group colors are swapped around.
    var Scrambled = false
    /// Malicious: whether the colors are washed out.
    var Faded = false
    /// Malicious: whether every piece is white.
    var AllWhite = false
    /// Which palette entry each group shows while scrambled.
    private(set) var Order = Array(0..<8)
    /// The color each group is drawn in right now (sRGB). The game itself always works with the group.
    private(set) var Shown = Looks.Palette

    /// A new random scramble over the first `Groups` groups: every one of them takes the color of a different one of them.
    ///
    /// - Parameter Groups: How many color groups are in play.
    func Reshuffle(Groups: Int) {
        let Count = min(max(Groups, 0), Self.Palette.count)
        var Fresh = Array(0..<8)
        if Count >= 2 {
            var Pool = Array(0..<Count)
            repeat {
                Pool.shuffle()
            } while Pool.enumerated().contains { $0.offset == $0.element }
            Fresh.replaceSubrange(0..<Count, with: Pool)
        }
        Order = Fresh
    }

    /// The color group `Kind` shows, after the Malicious color switches.
    ///
    /// - Parameter Kind: The color group.
    func ShownColor(_ Kind: Int) -> SIMD3<Float> {
        var Result = Scrambled ? Self.Palette[Order[Kind]] : Self.Palette[Kind]
        if Faded {
            let Gray = SIMD3<Float>(repeating: Result.Luminance)
            Result = Gray.Mixed(Result, Self.FadedKeep)
        }
        if AllWhite { Result = .one }
        return Result
    }

    /// Works out the shown colors again after a switch changes.
    func RefreshColors() {
        Shown = Self.Palette.indices.map { ShownColor($0) }
    }

    /// Roughness, metallic, specular and clear coat from the Specular and Metallic switches.
    var Surface: SIMD4<Float> {
        var Roughness = Self.MatteRoughness
        if MetallicEnabled { Roughness = Self.MetalRoughness }
        if SpecularEnabled { Roughness = Self.SpecularRoughness }
        return [Roughness, MetallicEnabled ? 1 : 0, SpecularEnabled || MetallicEnabled ? 1 : 0.5, SpecularEnabled ? 0.9 : 0]
    }

    /// The mesh of the current shape's body, or nil for the Glow shapes (which are only light).
    ///
    /// - Parameters:
    ///   - Shape: The piece shape.
    ///   - JoinMask: Which sides are joined to neighbors, one bit each.
    ///   - Shell: Whether the outline shell is wanted.
    private func BodyKey(_ Shape: BlockShape, _ JoinMask: Int, Shell: Bool) -> MeshKey? {
        switch Shape {
        case .Cube: .Cube
        case .Sphere, .JoinedSpheres: .Sphere
        case .Cone: .Cone
        case .Cylinder: .Cylinder
        case .RoundedCube: .RoundedCube
        case .Wireframe: .Wireframe(Shell: Shell)
        case .JoinedCubes: JoinMask == 0 ? .Cube : .JoinedCube(Mask: JoinMask, Shell: Shell)
        case .JoinedCylinders: JoinMask == 0 ? .Cylinder : .JoinedCylinder(Mask: JoinMask, Shell: Shell)
        case .Glow, .JoinedGlow: nil
        }
    }

    /// The hint pattern and its sizes for `Shape`, as the shader takes them.
    ///
    /// - Parameter Shape: The piece shape.
    private func PatternNumbers(_ Shape: BlockShape) -> SIMD4<Float> {
        switch Shape {
        case .Sphere, .JoinedSpheres: [HintPattern.Stripes.rawValue, 32, 0, 0]
        case .Cylinder, .JoinedCylinders: [HintPattern.Drum.rawValue, 32, Self.BlockSize / 2 / 6, 0]
        case .Cone, .Cube, .JoinedCubes, .Wireframe: [HintPattern.Checker3D.rawValue, Self.BlockSize / 8, 0, 0]
        default: [HintPattern.FaceChecker.rawValue, 5, 0, 0]
        }
    }

    /// The directions of the join bits: +X, -X, +Y, -Y, +Z, -Z.
    static let JoinDirections: [SIMD3<Float>] = [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]

    /// How a fading piece is drawn.
    struct Fade {
        /// How opaque the body of a fading piece is, from 0 to 1.
        var Body: Float = 1
        /// How opaque its outline is, from 0 to 1.
        var Edge: Float = 1
        /// What is left of the shine (the highlight, metal and clear coat).
        var Shine: Float = 1
    }

    /// Draws one piece standing at `Model`. `BridgeBits` are the join directions this piece draws the bridge for (its neighbor on
    /// the other side draws the rest). `Hinted` paints the idle hint's pattern in `HintTint`.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - Model: The piece-to-world transform.
    ///   - JoinMask: Which sides are joined to neighbors, one bit each.
    ///   - BridgeBits: Which join directions this piece draws the bridges for.
    ///   - HintTint: The hint pattern's color, or nil if not hinted.
    ///   - Fading: How faded the piece is, or nil if solid.
    ///   - Emission: Light the piece gives off.
    ///   - List: The render list to add to.
    func Draw(Kind: Int, Model: simd_float4x4, JoinMask: Int = 0, BridgeBits: Int = 0, HintTint: SIMD3<Float>? = nil,
              Fading: Fade? = nil, Emission: SIMD3<Float> = .zero, Into List: inout RenderList) {
        let Shape = CurrentShape
        let Color = Shown[Kind].Linear
        if Shape.IsGlow {
            DrawGlow(Color: Color, Model: Model, Bits: JoinMask & BridgeBits, Alpha: Fading?.Body ?? 1, Into: &List)
            return
        }
        guard let Key = BodyKey(Shape, JoinMask, Shell: false), let ShellKey = BodyKey(Shape, JoinMask, Shell: true) else { return }
        var Material = Surface
        var Alpha: Float = 1
        if let Fading {
            Alpha = Fading.Body
            Material.x = 1 + (Material.x - 1) * Fading.Shine
            Material.y *= Fading.Shine
            Material.z *= Fading.Shine
            Material.w *= Fading.Shine
        }
        var Body = MeshInstance(Model: Model, Color: SIMD4(Color, Alpha), Surface: Material, Emission: SIMD4(Emission, 0))
        if let HintTint {
            Body.Color = SIMD4(HintTint.Linear, Alpha)
            Body.Pattern = PatternNumbers(Shape)
        }
        // The joined meshes have their own slightly bigger shells; every other edge is the body scaled up.
        let IsShellMesh = Shape == .Wireframe || (JoinMask != 0 && (Shape == .JoinedCubes || Shape == .JoinedCylinders))
        let EdgeModel = IsShellMesh ? Model : Model * simd_float4x4(Scale: .init(repeating: Self.OutlineScale))
        if let Fading {
            List.Transparent.append((Key, Body, true, 1))
            if Fading.Edge > 0.01 {
                List.Transparent.append((ShellKey, MeshInstance(Model: EdgeModel, Color: [0, 0, 0, Fading.Edge], Pattern: [-1, 0, 0, 0]), false, 0))
            }
        } else {
            List.AddOpaque(Key, Body)
            List.AddOutline(ShellKey, EdgeModel)
        }
        if Shape == .JoinedSpheres {
            DrawRods(Body: Body, Model: Model, Bits: JoinMask & BridgeBits, Into: &List)
        }
    }

    /// Adds the rods that link a joined piece to its neighbors.
    ///
    /// - Parameters:
    ///   - Body: The settings shared by the rods.
    ///   - Model: The piece-to-world transform.
    ///   - Bits: Which join directions get a rod, one bit each.
    ///   - List: The render list to add to.
    private func DrawRods(Body: MeshInstance, Model: simd_float4x4, Bits: Int, Into List: inout RenderList) {
        let Width = Self.BlockSize * Self.BridgeFraction
        for (Index, Axis) in Self.JoinDirections.enumerated() where Bits & (1 << Index) != 0 {
            let Turn: simd_quatf
            if Axis.x != 0 {
                Turn = simd_quatf(Angle: .pi / 2, Axis: [0, 0, 1])
            } else if Axis.z != 0 {
                Turn = simd_quatf(Angle: .pi / 2, Axis: [1, 0, 0])
            } else {
                Turn = .Identity
            }
            let Place = Model * simd_float4x4(Position: Axis * Self.Pitch / 2, Rotation: Turn)
            var Rod = Body
            Rod.Model = Place * simd_float4x4(Scale: [Width, Self.Pitch, Width])
            List.AddOpaque(.Rod, Rod)
            let Edge = Width * Self.OutlineScale
            List.AddOutline(.Rod, Place * simd_float4x4(Scale: [Edge, Self.Pitch, Edge]))
        }
    }

    /// A soft ball of light: a big faint halo plus a small bright core, and a streak of small glows toward joined neighbors.
    ///
    /// - Parameters:
    ///   - Color: The light's color.
    ///   - Model: The piece-to-world transform.
    ///   - Bits: Which join directions get a link, one bit each.
    ///   - Alpha: How strong the glow is.
    ///   - List: The render list to add to.
    private func DrawGlow(Color: SIMD3<Float>, Model: simd_float4x4, Bits: Int, Alpha: Float, Into List: inout RenderList) {
        let Scale = simd_length(SIMD3(Model.columns.0.x, Model.columns.0.y, Model.columns.0.z))
        let Core = Color.Mixed(.one, 0.65)
        /// Adds one glowing sprite.
        ///
        /// - Parameters:
        ///   - Position: Where the glow goes, relative to the piece.
        ///   - Halo: The size of the soft outer glow.
        ///   - Heart: The size of the bright middle.
        func Add(_ Position: SIMD3<Float>, _ Halo: Float, _ Heart: Float) {
            let Params = SIMD4<Float>(SpriteFalloff.Glow.rawValue, 0, 0, 0)
            List.AdditiveSprites.append(SpriteInstance(PositionSize: SIMD4(Position, Halo * Scale), Color: SIMD4(Color, 0.85 * Alpha), Params: Params))
            List.AdditiveSprites.append(SpriteInstance(PositionSize: SIMD4(Position, Heart * Scale), Color: SIMD4(Core, Alpha), Params: Params))
        }
        Add(Model.Translation, Self.GlowHaloSize, Self.GlowCoreSize)
        guard CurrentShape == .JoinedGlow else { return }
        for (Index, Axis) in Self.JoinDirections.enumerated() where Bits & (1 << Index) != 0 {
            for Step in 0..<Self.GlowBridgeSteps {
                let Along = Float(Step + 1) / Float(Self.GlowBridgeSteps + 1)
                Add(Model.TransformPoint(Axis * Self.Pitch * Along), Self.GlowHaloSize * 0.6, Self.GlowCoreSize * 0.7)
            }
        }
    }
}
