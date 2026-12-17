//
//  AquaButtonStyle.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

import SwiftUI

/// A button in the glossy "gel" style of early Mac OS X's Aqua: a candy-like pill, lit from below, with a bright reflection
/// across its top, a dark rim, a soft shadow and black lettering.
struct AquaButtonStyle: ButtonStyle {
    /// Which gel the button is made of.
    var Gel: AquaGel = .Blue

    /// The button drawn around its label.
    ///
    /// - Parameter configuration: The label and whether the button is being pressed.
    func makeBody(configuration: Configuration) -> some View {
        AquaButtonBody(Configuration: configuration, Gel: Gel)
    }
}

extension ButtonStyle where Self == AquaButtonStyle {
    /// The blue Aqua button.
    static var Aqua: AquaButtonStyle { AquaButtonStyle() }

    /// An Aqua button of the given gel.
    ///
    /// - Parameter Gel: The color of the gel.
    static func Aqua(_ Gel: AquaGel) -> AquaButtonStyle { AquaButtonStyle(Gel: Gel) }
}
