//
//  GameMode.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// How the player plays a game: Zen has no limits, Timed gives a level a set time, Turn a set number of turns.
enum GameMode: Int, CaseIterable, Identifiable {
    case Zen, Timed, Turn

    /// The mode used until one is chosen.
    static let Default = GameMode.Zen

    /// Identifies the mode.
    var id: Int { rawValue }

    /// The name shown in Settings.
    var Name: String {
        switch self {
        case .Zen: "Zen"
        case .Timed: "Timed"
        case .Turn: "Turn"
        }
    }
}
