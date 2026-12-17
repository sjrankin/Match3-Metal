//
//  HUDLayout.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/16/26.
//

import CoreGraphics

/// Where the controls are on the screen, and so how much of it is left for the board. All in points, from the screen's top left.
/// The board is drawn centered, so whatever is reserved on one side is reserved on the other too.
nonisolated struct HUDLayout: Equatable {
    /// The most of the screen's width or height the board may take.
    static let LargestShare: CGFloat = 0.96
    /// The least, however much the controls ask for.
    static let SmallestShare: CGFloat = 0.3
    /// The clear space kept between the board and a control.
    static let Gap: CGFloat = 8

    /// The whole screen, safe area included.
    var Screen = CGSize.zero
    /// The safe area's inset from the top.
    var SafeTop: CGFloat = 0
    /// The safe area's inset from the bottom.
    var SafeBottom: CGFloat = 0
    /// The safe area's inset from the left.
    var SafeLeading: CGFloat = 0
    /// The safe area's inset from the right.
    var SafeTrailing: CGFloat = 0
    /// Where the Play button goes, whether or not it is showing.
    var PlayButton = CGRect.zero
    /// The clock and goal badges; empty when there are none.
    var Readouts = CGRect.zero

    /// A screen wider than it is tall has its controls in a column at each side; otherwise they are above and below the board.
    var IsWide: Bool { Screen.width > Screen.height }

    /// The shares of the screen's width and height the board can have. There may be more than one way of keeping clear of the
    /// controls; whichever shows the board largest is the one to use.
    var BoardShares: [(Width: Float, Height: Float)] {
        guard Screen.width > 0, Screen.height > 0 else { return [(Float(Self.LargestShare), Float(Self.LargestShare))] }
        if IsWide {
            // The side columns are as wide as the widest thing in the left one.
            let Column = max(PlayButton.maxX, Readouts.maxX) - SafeLeading
            let Side = max(SafeLeading, SafeTrailing) + Column + Self.Gap
            return [Shares(Side: Side, Edge: max(SafeTop, SafeBottom) + Self.Gap)]
        }
        let Below = Screen.height - PlayButton.minY + Self.Gap
        if Readouts.isEmpty { return [Shares(Side: 0, Edge: Below)] }
        // Keep under the readouts, or keep beside them.
        return [Shares(Side: 0, Edge: max(Below, Readouts.maxY + Self.Gap)),
                Shares(Side: Readouts.maxX + Self.Gap, Edge: Below)]
    }

    /// The shares left after reserving `Side` points at the left and right and `Edge` points at the top and bottom.
    ///
    /// - Parameters:
    ///   - Side: The width reserved on each side.
    ///   - Edge: The height reserved at the top and at the bottom.
    private func Shares(Side: CGFloat, Edge: CGFloat) -> (Width: Float, Height: Float) {
        func Clamped(_ Share: CGFloat) -> Float {
            Float(min(max(Share, Self.SmallestShare), Self.LargestShare))
        }
        return (Clamped(1 - 2 * Side / Screen.width), Clamped(1 - 2 * Edge / Screen.height))
    }
}
