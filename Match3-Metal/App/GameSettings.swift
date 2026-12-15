import Foundation

/// What the game remembers between launches: the board's size, colors and Blockers, the block shape, the removal speed and the
/// rest of the Settings window. The values are kept under the same names as the original game's.
extension UserDefaults {
    enum GameKey: String {
        case BoardType, Background, PlayMode, Width, Height, Colors, Blockers, BoardLayout, CubeWidth, CubeHeight, CubeDepth
        case BlockShape, RemovalSpeed, Lightning, BlockerZaps, Specular, Metallic, RemovalEffect, GameOverEffect, FrameRate, AttractSpin
    }

    func GameValue<Value>(_ Key: GameKey, _ Default: Value) -> Value {
        object(forKey: Key.rawValue) as? Value ?? Default
    }

    func GameInt(_ Key: GameKey, _ Default: Int, In Range: ClosedRange<Int>) -> Int {
        min(max(GameValue(Key, Default), Range.lowerBound), Range.upperBound)
    }

    func SaveGameValue(_ Value: Any, _ Key: GameKey) {
        set(Value, forKey: Key.rawValue)
    }
}
