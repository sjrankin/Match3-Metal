//
//  BackgroundKind.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// The choices for what is behind the board. Gray is a plain color; the others are sky shaders that fill the window.
enum BackgroundKind: Int, CaseIterable, Identifiable {
    case Gray, Sky, Night, StarFlight

    /// Identifies the choice.
    var id: Int { rawValue }

    /// The name shown in Settings.
    var Name: String {
        switch self {
        case .Gray: "Gray"
        case .Sky: "Sky"
        case .Night: "Night"
        case .StarFlight: "Star Flight"
        }
    }
}
