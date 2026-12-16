//
//  LevelFileTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Testing
@testable import Match3_Metal

@MainActor
struct LevelFileTests {
    private var Good: [String: Any] {
        ["Colors": 4, "Goals": [["Group": 1, "Remove": 9]], "Legend": ["c": ["Group": 2, "Count": 3], "r": ["Count": 2]],
         "Map": ["#c#r#", "#####", "..B##"]]
    }

    /// Parses one level from `Fields`.
    ///
    /// - Parameters:
    ///   - Fields: The level's JSON entry.
    ///   - Library: The library that reads it.
    private func Parse(_ Fields: [String: Any], _ Library: LevelLibrary) -> LevelDefinition? {
        Library.Parse(Fields, FileName: "Test.json", Position: 1, Number: 1, Place: "test")
    }

    /// Every shipped level file loads cleanly.
    @Test func ShippedFilesLoadWithoutProblems() {
        let Library = TestLibrary()
        #expect(Library.Problems.isEmpty, "\(Library.Problems)")
        #expect(Library.Count == 23)
        #expect(Set(Library.Levels.map(\.Id)).count == Library.Count)
    }

    /// A well-formed level reads as written.
    @Test func GoodLevelParses() throws {
        let Level = try #require(Parse(Good, TestLibrary()))
        #expect(Level.Dimensions == [5, 3, 0])
        #expect(Level.PresetGaps.count == 2)
        #expect(Level.PresetBlockers == [GridCell(2, 2)])
        #expect(Level.PresetPieces.count == 2)
        #expect(Level.TimeCount == 9)
    }

    /// A level can name the Wireframe shape.
    @Test func WireframeShapeIsFoundByName() throws {
        let Level = try #require(Parse(Good.merging(["Shape": "wireframe"]) { _, New in New }, TestLibrary()))
        #expect(Level.Shape == .Wireframe)
        #expect(BlockShape.Wireframe.IsCubeLike)
    }

    /// Each kind of mistake in a level is refused.
    @Test func BadLevelsAreRejected() {
        let Cases: [[String: Any]] = [
            ["Colors": 2], ["Goals": [Any]()], ["Goals": [["Group": 4, "Remove": 3]]], ["Map": [String]()], ["Map": ["##", "##"]],
            ["Map": ["#####", "##z##", "#####"]], ["Map": ["#.#.#", ".....", "#.#.#"]], ["Flow": ["vvvvx"]],
            ["Links": [["From": [0, 0], "To": [9, 9]]]], ["Shape": "Dodecahedron"], ["RemovalEffect": "Melt"],
            ["Legend": ["x": ["Type": "Blocker", "Count": 2]]], ["Turns": 0],
        ]
        for Change in Cases {
            let Library = TestLibrary()
            #expect(Parse(Good.merging(Change) { _, New in New }, Library) == nil, "\(Change)")
            #expect(!Library.Problems.isEmpty, "\(Change)")
        }
    }

    /// Shipped levels stay full as they are played.
    @Test func EveryShippedLevelStaysFull() {
        for Level in TestLibrary().Levels {
            let Model = BoardModel(Width: Level.Dimensions.x, Height: Level.Dimensions.y, ColorCount: Level.ColorCount,
                                   BlockerCount: Level.PresetBlockers.count, Seed: 4, PresetBlockers: Level.PresetBlockers,
                                   PresetGaps: Level.PresetGaps, PresetPieces: Level.PresetPieces, Flow: Level.Flow)
            for _ in 0..<15 {
                guard let Group = Model.PlayableGroups().randomElement() else {
                    Model.Shuffle()
                    continue
                }
                Model.Remove(Group)
                Model.Drop()
                #expect(Level.PresetGaps.allSatisfy { Model.GetPiece($0) == nil }, "\(Level.Id)")
            }
        }
    }

    /// The bot can finish every shipped level.
    @Test func BotFinishesEveryLevel() {
        for Level in TestLibrary().Levels {
            let Turns = Level.PlayOnce()
            #expect(Turns > 0 && Turns < LevelDefinition.TurnCap, "\(Level.Id): \(Turns) turns")
        }
    }

    /// The difficulty rating rises with the turns needed.
    @Test func DifficultyRisesWithTheTurnsNeeded() {
        #expect(LevelLibrary.DifficultyFor(MeanTurns: 1, AllowedTurns: 20) == 1)
        #expect(LevelLibrary.DifficultyFor(MeanTurns: 90, AllowedTurns: 20) == 10)
        #expect(LevelLibrary.DifficultyFor(MeanTurns: 10, AllowedTurns: 20) < LevelLibrary.DifficultyFor(MeanTurns: 19, AllowedTurns: 20))
    }
}
