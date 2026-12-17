//
//  AutoRotateTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import Foundation
import Testing
@testable import Match3_Metal

@MainActor
struct AutoRotateTests {
    /// A game that saves nothing anyone else reads.
    private func NewController() throws -> GameController {
        let Name = "AutoRotateTests.\(UUID().uuidString)"
        return GameController(Store: try #require(UserDefaults(suiteName: Name)))
    }

    /// Play stops the board turning, whether that was left on in Attract Mode or set by hand.
    ///
    /// - Parameter Attract: Whether Play is pressed from Attract Mode.
    @Test(arguments: [true, false])
    func PlayTurnsAutoRotateOff(Attract: Bool) throws {
        let Controller = try NewController()
        Controller.Attract = Attract
        Controller.AutoRotate = true
        Controller.Play()
        #expect(!Controller.AutoRotate)
        #expect(!Controller.Attract)
    }

    /// A level's "AutoRotate" is read, is off when not given, and must be true or false.
    @Test func LevelFileSaysWhetherTheBoardTurns() throws {
        let Library = TestLibrary()
        var Fields: [String: Any] = ["Colors": 4, "Goals": [["Group": 1, "Remove": 9]], "Map": ["#####", "#####", "#####"]]
        func Parse() -> LevelDefinition? {
            Library.Parse(Fields, FileName: "Test.json", Position: 1, Number: 1, Place: "test")
        }
        #expect(try #require(Parse()).AutoRotate == false)
        Fields["AutoRotate"] = true
        #expect(try #require(Parse()).AutoRotate)
        Fields["AutoRotate"] = "yes"
        #expect(Parse() == nil)
    }
}
