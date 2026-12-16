//
//  BlockerLight.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// A Blocker: a bright indigo ball of light that pulses, throwing off red, yellow and orange zaps like a plasma globe.
final class BlockerLight {
    private static let LightColor = SIMD3<Float>(0.24, 0.02, 0.8)
    private static let PulsePeriod: Float = 1.4
    private static let HaloSize: Float = 2.6
    private static let CoreSize: Float = 1.0
    private static let ZapInterval: Float = 0.035
    private static let Branches = 2...7
    private static let BranchReach: ClosedRange<Float> = 0.22...0.5
    private static let ZapWidth: Float = 0.09
    /// Seconds a Blocker takes to fly to a new cell.
    static let FlyDuration = 0.8
    private static let FlyDistance: Float = 90
    private static let FlyBend: Float = 25
    /// Brighter than 1 so the glow (bloom) picks them up: red, yellow, orange as hue, saturation, brightness.
    private static let ZapColors: [SIMD3<Float>] = [[0.0048, 0.945, 2.2], [0.1325, 0.8125, 2.4], [0.0580, 0.9583, 2.4]]
    private static let ColorVariation: Float = 0.1
    private static let HueVariation: Float = 0.03

    /// The cell's center in the board's own space.
    let Position: SIMD3<Float>
    /// The column of the Blocker's cell.
    let Column: Int
    /// The row of the Blocker's cell.
    let Row: Int
    /// Swells in from nothing when a Blocker has just moved here.
    var Grow: Float = 1
    private let Phase = Float.random(in: 0..<(2 * .pi))
    private var Clock: Float = 0
    private var SinceZap: Float = 1
    /// Each zap: a path (relative to the center, in camera axes), its width and its color.
    private var Zaps: [(Path: [SIMD3<Float>], Width: Float, Color: SIMD3<Float>)] = []
    /// The flight of a won level, in world space.
    private var Flight: (Start: SIMD3<Float>, Bend: SIMD3<Float>, End: SIMD3<Float>)?
    private var FlightProgress: Float = 0

    /// Whether the light is on its way to another cell.
    var IsFlying: Bool { Flight != nil }

    /// A light standing in a cell at a board-space position.
    ///
    /// - Parameters:
    ///   - Column: The cell's column.
    ///   - Row: The cell's row.
    ///   - Position: The cell's center, in board space.
    init(Column: Int, Row: Int, Position: SIMD3<Float>) {
        self.Column = Column
        self.Row = Row
        self.Position = Position
    }

    /// Flies off on a randomly curving path until it is far outside the view. `Right`, `Up` and `Toward` are the camera's axes.
    ///
    /// - Parameters:
    ///   - Start: Where the light starts, in world space.
    ///   - Right: The camera's right vector.
    ///   - Up: The camera's up vector.
    ///   - Toward: The direction toward the camera.
    func FlyAway(Start: SIMD3<Float>, Right: SIMD3<Float>, Up: SIMD3<Float>, Toward: SIMD3<Float>) {
        let Angle = Float.random(in: 0..<(2 * .pi))
        let Across = Right * cos(Angle) + Up * sin(Angle)
        let Aside = Right * -sin(Angle) + Up * cos(Angle)
        let End = Start + Across * Self.FlyDistance
        let Bend = (Start + End) / 2 + Aside * Float.random(in: -1...1) * Self.FlyBend + Toward * Float.random(in: 0...Self.FlyBend)
        Flight = (Start, Bend, End)
    }

    /// `Progress` is 0 to 1 through the flight.
    ///
    /// - Parameter Progress: How far along the flight it is, from 0 to 1.
    func SetFlight(_ Progress: Float) {
        FlightProgress = Progress
    }

    /// Advances the pulse, the flight and, if `Zapping`, the zaps.
    ///
    /// - Parameters:
    ///   - Delta: Seconds since the last step.
    ///   - Zapping: Whether the light may zap its neighbors.
    func Advance(_ Delta: Float, Zapping: Bool) {
        Clock += Delta
        SinceZap += Delta
        if !Zapping {
            Zaps = []
        } else if SinceZap >= Self.ZapInterval {
            SinceZap = 0
            Zaps = (0..<Int.random(in: Self.Branches)).map { _ in
                let Angle = Float.random(in: 0..<(2 * .pi))
                let Tip = SIMD3<Float>(cos(Angle), sin(Angle), 0) * Float.random(in: Self.BranchReach)
                return (RibbonBatch.JaggedPath(.zero, Tip, Spread: 0.28, Rounds: 3), Self.ZapWidth * Float.random(in: 0.7...1.3), Self.VariedColor())
            }
        }
    }

    /// One of the zap colors, varied at random in hue, saturation and brightness.
    private static func VariedColor() -> SIMD3<Float> {
        let Base = ZapColors.randomElement() ?? ZapColors[0]
        var Hue = (Base.x + Float.random(in: -HueVariation...HueVariation)).truncatingRemainder(dividingBy: 1)
        if Hue < 0 { Hue += 1 }
        let Saturation = min(max(Base.y * Float.random(in: (1 - ColorVariation)...(1 + ColorVariation)), 0), 1)
        let Value = Base.z * Float.random(in: (1 - ColorVariation)...(1 + ColorVariation))
        // Hue, saturation and brightness (which stays above 1) to red, green and blue.
        let Sector = Hue * 6
        let Fraction = Sector - Sector.rounded(.down)
        let P = Value * (1 - Saturation)
        let Q = Value * (1 - Saturation * Fraction)
        let T = Value * (1 - Saturation * (1 - Fraction))
        switch Int(Sector) % 6 {
        case 0: return [Value, T, P]
        case 1: return [Q, Value, P]
        case 2: return [P, Value, T]
        case 3: return [P, Q, Value]
        case 4: return [T, P, Value]
        default: return [Value, P, Q]
        }
    }

    /// The light's world position, along its arc while flying.
    ///
    /// - Parameter Board: The board-to-world transform.
    func WorldPosition(_ Board: simd_float4x4) -> SIMD3<Float> {
        guard let Flight else { return Board.TransformPoint(Position) }
        let T = FlightProgress
        let A = Flight.Start + (Flight.Bend - Flight.Start) * T
        let B = Flight.Bend + (Flight.End - Flight.Bend) * T
        return A + (B - A) * T
    }

    /// Adds the light, its halo and its zaps to `List`.
    ///
    /// - Parameters:
    ///   - Board: The board-to-world transform.
    ///   - Camera: The camera's position.
    ///   - Right: The camera's right vector.
    ///   - Up: The camera's up vector.
    ///   - List: The render list to add to.
    func Draw(Board: simd_float4x4, Camera: SIMD3<Float>, Right: SIMD3<Float>, Up: SIMD3<Float>, Into List: inout RenderList) {
        let Center = WorldPosition(Board)
        let Swell = 0.5 + 0.5 * sin(2 * .pi * Clock / Self.PulsePeriod + Phase)
        let Halo = Self.HaloSize * (0.85 + 0.3 * Swell) * Grow
        List.Balls.append(MeshInstance(
            Model: simd_float4x4(Position: Center, Scale: .init(repeating: Halo)),
            Color: SIMD4(Self.LightColor.Linear, 0.8 + 0.2 * Swell)))
        List.Balls.append(MeshInstance(
            Model: simd_float4x4(Position: Center, Scale: .init(repeating: Self.CoreSize * Grow)),
            Color: SIMD4(Self.LightColor.Mixed(.one, 0.2).Linear, 0.92 + 0.08 * Swell)))
        var Batch = RibbonBatch(Additive: false, DepthTest: true)
        for Zap in Zaps {
            let Path = Zap.Path.map { Center + (Right * $0.x + Up * $0.y) * Grow }
            Batch.AddRibbon(Path, Width: Zap.Width, Camera: Camera, Color: SIMD4(Zap.Color, 1))
        }
        List.Ribbons.append(Batch)
    }
}
