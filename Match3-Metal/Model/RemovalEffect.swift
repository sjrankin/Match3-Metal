//
//  RemovalEffect.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// How removed pieces leave. New ones go on the end, so a remembered choice keeps meaning the same thing.
enum RemovalEffect: Int, CaseIterable, Identifiable {
    case FlyAway, MiniMe, Explode, Disappear, SpinShrink, SpinVanish, Smoke, GlowingHot, Puddling, Liquid, Superball

    /// Whether the pieces are gone at once and something else is drawn where each stood.
    var RemovesInBursts: Bool { self == .Smoke || self == .Puddling || self == .Liquid }

    /// Identifies the effect.
    var id: Int { rawValue }

    /// The name shown in Settings.
    var Name: String {
        switch self {
        case .FlyAway: "Fly Away"
        case .MiniMe: "Mini Me"
        case .Explode: "Explode"
        case .Disappear: "Disappear"
        case .SpinShrink: "Spin and Shrink"
        case .SpinVanish: "Spin then Vanish"
        case .Smoke: "Puff of Smoke"
        case .GlowingHot: "Glowing Hot"
        case .Puddling: "Puddling"
        case .Liquid: "Liquid"
        case .Superball: "Superball"
        }
    }
}
