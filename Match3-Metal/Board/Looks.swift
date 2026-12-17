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
    /// A point on an egg's outline: how far out from its axis (x) and how high (y), `Down` radians from the top. The top is
    /// the narrower end.
    ///
    /// - Parameter Down: From 0 at the top to pi at the bottom.
    static func EggProfile(_ Down: Float) -> SIMD2<Float> {
        SIMD2(0.39 * sin(Down) * (1 - 0.13 * cos(Down)), 0.48 * cos(Down))
    }

    /// A torus, from its middle to the middle of its tube, and the tube's radius.
    static let TorusRadius: Float = 0.285
    static let TorusTube: Float = 0.195
    /// The size of a floating symbol: inside a wireframe, and in a glow, which has nothing around it to crowd the symbol.
    private static let SymbolSpriteSize: Float = 0.55
    private static let GlowSymbolSpriteSize: Float = 0.9
    /// How a symbol is placed, as the shader reads it from the pattern's `w`; 0 paints it on each face.
    static let ConeMark: Float = 1
    static let SphereMark: Float = 2
    static let RodMark: Float = 3
    /// How far up and to the left a counting piece's floating symbol goes.
    private static let SymbolAside: Float = 0.22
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

    /// sRGB. Chosen so the groups can be told apart with red-green or blue-yellow color blindness: they differ in lightness as
    /// well as hue, and the first ones dealt differ the most. In order: blue, ice white, dark red, orange, sky blue, violet,
    /// mauve, yellow.
    static let ColorblindPalette: [SIMD3<Float>] = [
        [0.37, 0.44, 1.00], [0.86, 0.99, 1.00], [0.54, 0.13, 0.11], [0.91, 0.54, 0.00],
        [0.17, 0.77, 1.00], [0.33, 0.21, 0.63], [0.62, 0.40, 0.51], [1.00, 0.83, 0.20],
    ]

    /// The colors the groups are given, before any Malicious switch.
    ///
    /// - Parameter Colorblind: Whether the colorblind-friendly colors are wanted.
    static func Colors(Colorblind: Bool) -> [SIMD3<Float>] {
        Colorblind ? ColorblindPalette : Palette
    }

    /// Whether the colorblind-friendly colors are in use.
    var Colorblind = false
    /// Whether pieces are marked with their group's symbol.
    var Symbols = false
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

    /// The color group `Kind` shows, from the chosen palette and after the Malicious color switches.
    ///
    /// - Parameter Kind: The color group.
    func ShownColor(_ Kind: Int) -> SIMD3<Float> {
        let Base = Self.Colors(Colorblind: Colorblind)
        var Result = Scrambled ? Base[Order[Kind]] : Base[Kind]
        if Faded {
            let Gray = SIMD3<Float>(repeating: Result.Luminance)
            Result = Gray.Mixed(Result, Self.FadedKeep)
        }
        if AllWhite { Result = .one }
        return Result
    }

    /// The symbol group `Kind` is marked with, or nil for none. A symbol goes with its color: it is swapped around when the colors
    /// are, and hidden while the Malicious switches take the color away.
    ///
    /// - Parameter Kind: The color group.
    func ShownSymbol(_ Kind: Int) -> PieceSymbol? {
        guard Symbols, !Faded, !AllWhite else { return nil }
        return PieceSymbol(rawValue: Scrambled ? Order[Kind] : Kind)
    }

    /// Works out the shown colors again after a setting changes.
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
        case .Torus: .Torus(Shell: Shell)
        case .Egg: .Egg
        case .TriangularPrism, .HexagonalPyramid, .HexagonalPrism, .Tetrahedron, .Icosidodecahedron, .Octahedron, .Dodecahedron,
             .SmallStellatedDodecahedron: .Solid(Shape)
        }
    }

    /// The hint pattern and its sizes for `Shape`, as the shader takes them.
    ///
    /// - Parameter Shape: The piece shape.
    private func PatternNumbers(_ Shape: BlockShape) -> SIMD4<Float> {
        switch Shape {
        case .Sphere, .JoinedSpheres, .Egg: [HintPattern.Stripes.rawValue, 32, 0, 0]
        case .Cylinder, .JoinedCylinders: [HintPattern.Drum.rawValue, 32, Self.BlockSize / 2 / 6, 0]
        case .Cone, .Cube, .JoinedCubes, .Wireframe, .Torus, .TriangularPrism, .HexagonalPyramid, .HexagonalPrism, .Tetrahedron,
             .Icosidodecahedron, .Octahedron, .Dodecahedron, .SmallStellatedDodecahedron: [HintPattern.Checker3D.rawValue, Self.BlockSize / 8, 0, 0]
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
    ///   - Counting: Whether a countdown number is drawn over the middle of the piece, so its symbol has to move aside.
    ///   - List: The render list to add to.
    func Draw(Kind: Int, Model: simd_float4x4, JoinMask: Int = 0, BridgeBits: Int = 0, HintTint: SIMD3<Float>? = nil,
              Fading: Fade? = nil, Emission: SIMD3<Float> = .zero, Counting: Bool = false,
              Into List: inout RenderList) {
        let Shape = CurrentShape
        let Color = Shown[Kind].Linear
        if Shape.IsGlow {
            DrawGlow(Color: Color, Model: Model, Bits: JoinMask & BridgeBits, Alpha: Fading?.Body ?? 1, Into: &List)
            AddSymbolSprite(Kind, Model: Model, Alpha: Fading?.Body ?? 1, Counting: Counting, Into: &List)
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
        // A wireframe has no faces to mark, so its symbol floats inside it. On the others the shader paints it on the faces: the
        // emission's w is the symbol's number plus one, negated to move it to a corner.
        if Shape == .Wireframe || Shape == .Torus {
            AddSymbolSprite(Kind, Model: Model, Alpha: Alpha, Counting: Counting, Into: &List)
        } else if let Symbol = ShownSymbol(Kind) {
            Body.Emission.w = Float(Symbol.rawValue + 1) * (Counting ? -1 : 1)
        }
        // How the shader has to place the symbol. (The hint patterns leave `w` unused.) A cone narrows toward the top, so its
        // symbol sits lower and is smaller. A sphere has no faces, so its symbol turns to face the viewer.
        if Shape == .Cone { Body.Pattern.w = Self.ConeMark }
        // The many-faced solids are marked like spheres: a symbol across several faces still reads as one, seen head on.
        if Shape == .Sphere || Shape == .JoinedSpheres || Shape == .Egg || Key == .Solid(Shape) { Body.Pattern.w = Self.SphereMark }
        // The joined meshes have their own slightly bigger shells; every other edge is the body scaled up.
        let IsShellMesh = Shape == .Wireframe || Shape == .Torus || (JoinMask != 0 && (Shape == .JoinedCubes || Shape == .JoinedCylinders))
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
            // A rod covers part of the spheres at both its ends, so it carries their symbol on across itself.
            Rod.Pattern.w = Self.RodMark
            Rod.Model = Place * simd_float4x4(Scale: [Width, Self.Pitch, Width])
            List.AddOpaque(.Rod, Rod)
            let Edge = Width * Self.OutlineScale
            List.AddOutline(.Rod, Place * simd_float4x4(Scale: [Edge, Self.Pitch, Edge]))
        }
    }

    /// Adds the symbol of a piece that has no faces to paint it on, as a mark that faces the camera.
    ///
    /// - Parameters:
    ///   - Kind: The color group.
    ///   - Model: The piece-to-world transform.
    ///   - Alpha: How opaque the mark is.
    ///   - Counting: Whether the mark has to leave the middle to a countdown number.
    ///   - List: The render list to add to.
    private func AddSymbolSprite(_ Kind: Int, Model: simd_float4x4, Alpha: Float, Counting: Bool, Into List: inout RenderList) {
        guard let Symbol = ShownSymbol(Kind) else { return }
        let Scale = simd_length(SIMD3(Model.columns.0.x, Model.columns.0.y, Model.columns.0.z))
        let Width = (CurrentShape.IsGlow ? Self.GlowSymbolSpriteSize : Self.SymbolSpriteSize) * Scale * (Counting ? 0.65 : 1)
        let Aside = Counting ? Self.SymbolAside * Scale : 0
        // A torus's hole is too small to hold the symbol, so it goes just in front of the ring.
        let Spot = CurrentShape == .Torus ? Model.TransformPoint([0, 0, Self.TorusTube + 0.14]) : Model.Translation
        List.SymbolSprites.append(SpriteInstance(PositionSize: SIMD4(Spot, Width), Color: [1, 1, 1, Alpha],
                                                 Params: [SpriteFalloff.Symbol.rawValue, Float(Symbol.rawValue), -Aside, Aside]))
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
