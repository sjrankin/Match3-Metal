import CoreGraphics
import Foundation

/// The state of the press in progress, and the last tap that missed the board.
struct GestureTracking {
    var Dragging = false
    var LastLocation = CGPoint.zero
    /// When the last tap off the board happened (nil = none) and where.
    var LastMiss: (Time: Date, Location: CGPoint)?
}
