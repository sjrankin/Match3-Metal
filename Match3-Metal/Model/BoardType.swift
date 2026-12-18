//
//  BoardType.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/16/26.
//

/// The kinds of board. The raw values are what the settings remember.
enum BoardType: Int, CaseIterable, Identifiable {
    /// One flat board.
    case Flat
    /// Pieces over the surface of a box.
    case Cube
    /// Two flat boards that cross in the middle: a "+" seen from above.
    case Plus
    /// A plus with a third board lying level through its middle, so that each board crosses the other two.
    case TriPlane

    /// Identifies the kind.
    var id: Int { rawValue }

    /// The name shown in Settings.
    var Name: String {
        switch self {
        case .Flat: "2D Board"
        case .Cube: "3D Cube"
        case .Plus: "3D Plus"
        case .TriPlane: "3D Triple Plane"
        }
    }
}
