//
//  ScreenShape.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/16/26.
//

import SwiftUI

/// The size of the safe area and how far it is inset, as measured together.
nonisolated struct ScreenShape: Equatable {
    /// The size of the safe area.
    var Size: CGSize
    /// How far the safe area is from each edge of the screen.
    var Insets: EdgeInsets

    /// The size of the whole screen.
    var Full: CGSize {
        CGSize(width: Size.width + Insets.leading + Insets.trailing, height: Size.height + Insets.top + Insets.bottom)
    }
}
