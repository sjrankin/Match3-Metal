//
//  SeededGenerator.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

/// A small, seedable random number generator (SplitMix64), so deals can be repeated in tests and level checks.
struct SeededGenerator: RandomNumberGenerator {
    private var State: UInt64

    /// A `Seed` of 0 picks a random one.
    ///
    /// - Parameter Seed: The random seed, or 0 for a random one.
    init(Seed: UInt64 = 0) {
        State = Seed == 0 ? UInt64.random(in: 1...UInt64.max) : Seed
    }

    /// The next number in the sequence.
    mutating func next() -> UInt64 {
        State &+= 0x9E37_79B9_7F4A_7C15
        var Z = State
        Z = (Z ^ (Z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        Z = (Z ^ (Z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Z ^ (Z >> 31)
    }
}
