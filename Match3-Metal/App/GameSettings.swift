//
//  GameSettings.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Foundation

/// What the game remembers between launches: the board's size, colors and Blockers, the block shape, the removal speed and the
/// rest of the Settings window. The values are kept under the same names as the original game's.
extension UserDefaults {
    enum GameKey: String {
        case BoardType, Background, PlayMode, Width, Height, Colors, Blockers, BoardLayout, CubeWidth, CubeHeight, CubeDepth
        case BlockShape, RemovalSpeed, Lightning, BlockerZaps, Specular, Metallic, RemovalEffect, GameOverEffect, FrameRate, AttractSpin, ColorblindColors, PieceSymbols, Hints
    }

    /// The saved value for `Key`, or `Default` if none is saved or it has another type.
    ///
    /// - Parameters:
    ///   - Key: The setting to read.
    ///   - Default: The value to use if none is saved.
    func GameValue<Value>(_ Key: GameKey, _ Default: Value) -> Value {
        object(forKey: Key.rawValue) as? Value ?? Default
    }

    /// The saved whole number for `Key` (or `Default`), limited to `Range`.
    ///
    /// - Parameters:
    ///   - Key: The setting to read.
    ///   - Default: The value to use if none is saved.
    ///   - Range: The limits the number is held to.
    func GameInt(_ Key: GameKey, _ Default: Int, In Range: ClosedRange<Int>) -> Int {
        min(max(GameValue(Key, Default), Range.lowerBound), Range.upperBound)
    }

    /// Saves `Value` under `Key`.
    ///
    /// - Parameters:
    ///   - Value: The value to save.
    ///   - Key: The setting it is saved under.
    func SaveGameValue(_ Value: Any, _ Key: GameKey) {
        set(Value, forKey: Key.rawValue)
    }
}
