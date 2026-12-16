//
//  BoltDrawing.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import simd

/// Shared pieces for drawing electrical zaps: a jagged path and a camera-facing ribbon along it.
extension RibbonBatch {
    /// A jagged path from `From` to `To`: the midpoint of each segment is pushed sideways by a random amount, repeatedly.
    ///
    /// - Parameters:
    ///   - From: Where the path starts.
    ///   - To: Where it ends.
    ///   - Spread: How far the path strays from a straight line.
    ///   - Rounds: How many times each segment is split.
    static func JaggedPath(_ From: SIMD3<Float>, _ To: SIMD3<Float>, Spread: Float, Rounds: Int = 5) -> [SIMD3<Float>] {
        var Points = [From, To]
        var Offset = simd_distance(From, To) * Spread
        for _ in 0..<Rounds {
            var Next: [SIMD3<Float>] = []
            Next.reserveCapacity(Points.count * 2)
            for Index in 0..<(Points.count - 1) {
                let A = Points[Index]
                let B = Points[Index + 1]
                let Side = simd_cross(B - A, .RandomIn(-1...1))
                let Length = simd_length(Side)
                Next.append(A)
                Next.append((A + B) / 2 + (Length > 0.000001 ? Side / Length : .zero) * Float.random(in: -Offset...Offset))
            }
            Next.append(Points[Points.count - 1])
            Points = Next
            Offset *= 0.55
        }
        return Points
    }

    /// A camera-facing ribbon along `Path`, thickest in the middle, tapering to a point at each end. Consecutive ribbons are joined
    /// by doubled (degenerate) vertices.
    ///
    /// - Parameters:
    ///   - Path: The points the ribbon follows.
    ///   - Width: The ribbon's width.
    ///   - Camera: The camera's position, which the ribbon faces.
    ///   - Color: The ribbon's color.
    mutating func AddRibbon(_ Path: [SIMD3<Float>], Width: Float, Camera: SIMD3<Float>, Color: SIMD4<Float>) {
        let Count = Path.count
        guard Count > 1 else { return }
        for Index in 0..<Count {
            let Tangent = Path[min(Index + 1, Count - 1)] - Path[max(Index - 1, 0)]
            let View = Camera - Path[Index]
            var Side = simd_cross(Tangent, View)
            let Length = simd_length(Side)
            Side = Length > 0.000001 ? Side / Length : .zero
            let Half = Side * Width * 0.5 * sin(.pi * Float(Index) / Float(Count - 1))
            let Left = RibbonVertex(Position: SIMD4(Path[Index] - Half, 1), Color: Color)
            if Index == 0 { Vertices.append(Left) }
            Vertices.append(Left)
            Vertices.append(RibbonVertex(Position: SIMD4(Path[Index] + Half, 1), Color: Color))
        }
        Vertices.append(RibbonVertex(Position: SIMD4(Path[Count - 1], 1), Color: Color))
    }
}
