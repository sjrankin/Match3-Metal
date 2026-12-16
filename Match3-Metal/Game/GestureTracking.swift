//
//  GestureTracking.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import CoreGraphics
import Foundation

/// The state of the press in progress, and the last tap that missed the board.
struct GestureTracking {
    /// Whether the press has become a drag.
    var Dragging = false
    /// Where the pointer was at the last drag update.
    var LastLocation = CGPoint.zero
    /// When the last tap off the board happened (nil = none) and where.
    var LastMiss: (Time: Date, Location: CGPoint)?
}
