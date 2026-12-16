//
//  GameOverEffect.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/15/26.
//

/// How a board is blown apart when a game ends. New ones go on the end, so a remembered choice keeps meaning the same thing.
enum GameOverEffect: Int, CaseIterable, Identifiable {
    case Explosion, MiniMeExplosion

    /// Identifies the effect.
    var id: Int { rawValue }

    /// The name shown in Settings.
    var Name: String {
        switch self {
        case .Explosion: "Explosion"
        case .MiniMeExplosion: "Mini Me Explosion"
        }
    }
}
