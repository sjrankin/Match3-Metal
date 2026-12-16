//
//  GridCell.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

/// A cell of the 2D board: x is the column, y the row (row 0 at the top).
typealias GridCell = SIMD2<Int>

/// A cell of the cube: x to the right, y up, z toward the front.
typealias CubeCell = SIMD3<Int>
