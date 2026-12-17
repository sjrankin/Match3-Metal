//
//  IdleHintTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import Testing
@testable import Match3_Metal

struct IdleHintTests {
    @Test func AHintIsDueAfterTheDelay() {
        var Hint = IdleHint()
        let Early = Hint.Tick(IdleHint.Delay - 1, Allowed: true, Shape: .Cube)
        let Due = Hint.Tick(1, Allowed: true, Shape: .Cube)
        #expect(!Early)
        #expect(Due)
    }

    @Test func NoHintIsDueWhenTurnedOff() {
        var Hint = IdleHint()
        Hint.Enabled = false
        let WhileOff = Hint.Tick(IdleHint.Delay * 2, Allowed: true, Shape: .Cube)
        // Turning hints back on starts the wait over rather than showing one at once.
        Hint.Enabled = true
        let JustBack = Hint.Tick(1, Allowed: true, Shape: .Cube)
        #expect(!WhileOff)
        #expect(!JustBack)
    }
}
