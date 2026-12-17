//
//  GameOverNoticeTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import Foundation
import Testing
@testable import Match3_Metal

@MainActor
struct GameOverNoticeTests {
    /// "Game over" belongs to the board that ran out of moves: a new game started before its pieces have finished exploding must
    /// not carry the notice with it.
    ///
    /// - Parameter Seconds: How long after running out of moves the new game starts: before the explosion, and during it.
    @Test(arguments: [1.0, 2.1])
    func ANewGameClearsTheNotice(Seconds: Double) throws {
        let Store = try #require(UserDefaults(suiteName: "GameOverNoticeTests \(Seconds)"))
        let Controller = GameController(Store: Store, Options: LaunchOptions(Arguments: []))
        Controller.OnNoPlayableGroups()
        #expect(Controller.AttractGameOver)
        Controller.Timers.Tick(Seconds)
        Controller.StartGame()
        for _ in 0..<200 { Controller.Timers.Tick(0.1) }
        #expect(!Controller.AttractGameOver)
    }
}
