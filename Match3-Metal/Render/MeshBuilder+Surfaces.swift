//
//  MeshBuilder+Surfaces.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/18/26.
//

import simd

/// Whole surfaces that change shape from one frame to the next, such as a stream of liquid or a puddle.
extension MeshBuilder {
    /// One ring of a tube.
    private struct TubeRing {
        /// The middle of the ring.
        let Center: SIMD3<Float>
        /// The way the tube runs here.
        let Axis: SIMD3<Float>
        /// Two directions across the tube.
        let Across: SIMD3<Float>
        let Around: SIMD3<Float>
        /// The ring's radius.
        let Radius: Float
        /// How far its surface leans along the axis: 0 on the tube itself, toward 1 at the rounded ends.
        let Lean: Float
    }

    /// A smooth tube, round at both ends, that follows `Path` with the radius given at each point.
    ///
    /// - Parameters:
    ///   - Path: The points the tube's middle passes through, in order.
    ///   - Radii: The tube's radius at each point.
    ///   - Sides: How many sides go around.
    mutating func AddTube(Path: [SIMD3<Float>], Radii: [Float], Sides: Int = 10) {
        guard Path.count >= 2, Radii.count == Path.count else { return }
        var Rings: [TubeRing] = []
        var Across = SIMD3<Float>.zero
        for Index in Path.indices {
            let Along = Path[min(Index + 1, Path.count - 1)] - Path[max(Index - 1, 0)]
            let Axis = simd_length(Along) > 0.00001 ? simd_normalize(Along) : SIMD3<Float>(0, -1, 0)
            // Carried along the tube so that it does not twist.
            if Index == 0 {
                Across = simd_cross(Axis, abs(Axis.y) < 0.9 ? [0, 1, 0] : [1, 0, 0])
            } else {
                Across -= Axis * simd_dot(Across, Axis)
            }
            Across = simd_length(Across) > 0.00001 ? simd_normalize(Across) : simd_cross(Axis, [1, 0, 0])
            Rings.append(TubeRing(Center: Path[Index], Axis: Axis, Across: Across, Around: simd_cross(Axis, Across),
                                  Radius: Radii[Index], Lean: 0))
        }
        // Rounded ends: two more rings, closing in, and then a point.
        let First = Rings[0]
        let Last = Rings[Rings.count - 1]
        let Leans: [Float] = [0.5, 0.87]
        let Tail = Leans.map { Lean in
            TubeRing(Center: First.Center - First.Axis * First.Radius * Lean, Axis: First.Axis, Across: First.Across,
                     Around: First.Around, Radius: First.Radius * (1 - Lean * Lean).squareRoot(), Lean: -Lean)
        }
        let Head = Leans.map { Lean in
            TubeRing(Center: Last.Center + Last.Axis * Last.Radius * Lean, Axis: Last.Axis, Across: Last.Across,
                     Around: Last.Around, Radius: Last.Radius * (1 - Lean * Lean).squareRoot(), Lean: Lean)
        }
        let All = Tail.reversed() + Rings + Head
        var Rows: [[UInt32]] = []
        for Ring in All {
            let Flat = (1 - Ring.Lean * Ring.Lean).squareRoot()
            Rows.append((0..<Sides).map { Side in
                let Angle = 2 * Float.pi * Float(Side) / Float(Sides)
                let Out = Ring.Across * cos(Angle) + Ring.Around * sin(Angle)
                return AddVertex(Ring.Center + Out * Ring.Radius, simd_normalize(Out * Flat + Ring.Axis * Ring.Lean))
            })
        }
        for Row in 0..<(Rows.count - 1) {
            for Side in 0..<Sides {
                let Next = (Side + 1) % Sides
                AppendQuad(Rows[Row][Side], Rows[Row][Next], Rows[Row + 1][Next], Rows[Row + 1][Side])
            }
        }
        // The rings turn counter-clockwise seen from the front of the tube, which fixes which way each face is wound.
        let TailPole = AddVertex(All[0].Center - All[0].Axis * All[0].Radius * 0.2, -All[0].Axis)
        let FrontPole = AddVertex(All[All.count - 1].Center + All[All.count - 1].Axis * All[All.count - 1].Radius * 0.2,
                              All[All.count - 1].Axis)
        for Side in 0..<Sides {
            let Next = (Side + 1) % Sides
            AppendTriangle(Rows[0][Next], Rows[0][Side], TailPole)
            AppendTriangle(Rows[Rows.count - 1][Side], Rows[Rows.count - 1][Next], FrontPole)
        }
    }

    /// A puddle lying on the floor around the origin: flat on top, with an uneven edge that thins out to nothing.
    ///
    /// - Parameters:
    ///   - Outline: How far out the edge is at each of a ring of evenly spaced directions.
    ///   - Thickness: How deep the puddle is at its middle.
    ///   - Rings: How many bands go from the middle to the edge.
    mutating func AddPuddle(Outline: [Float], Thickness: Float, Rings: Int = 5) {
        let Segments = Outline.count
        guard Segments >= 3, Rings >= 1 else { return }
        let Middle = AddVertex([0, Thickness, 0], [0, 1, 0])
        var Rows: [[UInt32]] = []
        for Ring in 1...Rings {
            let Share = Float(Ring) / Float(Rings)
            // Flat for most of the way, then rolling off to nothing at the edge.
            let Height = Thickness * (1 - pow(Share, 6))
            let Slope = 6 * Thickness * pow(Share, 5)
            Rows.append((0..<Segments).map { Segment in
                let Angle = 2 * Float.pi * Float(Segment) / Float(Segments)
                let Out = SIMD3<Float>(cos(Angle), 0, sin(Angle))
                let Reach = max(Outline[Segment], 0.0001)
                return AddVertex(Out * Reach * Share + [0, Height, 0], simd_normalize(Out * (Slope / Reach) + [0, 1, 0]))
            })
        }
        // Seen from above, the directions go round clockwise, so these are wound the other way round.
        for Segment in 0..<Segments {
            AppendTriangle(Middle, Rows[0][(Segment + 1) % Segments], Rows[0][Segment])
        }
        for Ring in 0..<(Rings - 1) {
            for Segment in 0..<Segments {
                let Next = (Segment + 1) % Segments
                AppendQuad(Rows[Ring][Segment], Rows[Ring][Next], Rows[Ring + 1][Next], Rows[Ring + 1][Segment])
            }
        }
    }
}
