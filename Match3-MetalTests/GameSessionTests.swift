import Foundation
import Testing
@testable import Match3_Metal

@MainActor
struct GameSessionTests {
    private func Session(_ Mode: GameMode) -> GameSession {
        let Result = GameSession()
        Result.Start(Mode: Mode, Level: .Default(Is3D: false, Size: [11, 11, 0]))
        return Result
    }

    @Test func ZenPlaysOnAfterTheGoal() {
        let Zen = Session(.Zen)
        for _ in 0..<20 { Zen.RecordRemoval(Kind: 0, Size: 3) }
        #expect(Zen.GoalMet)
        #expect(Zen.CanPlay)
    }

    @Test func TurnModeWinsOrRunsOutOfTurns() {
        let Won = Session(.Turn)
        for _ in 0..<15 { Won.RecordRemoval(Kind: 0, Size: 3) }
        #expect(Won.Current == .Won)
        let Lost = Session(.Turn)
        for _ in 0..<17 { Lost.RecordRemoval(Kind: 2, Size: 3) }
        #expect(Lost.Current == .Lost)
    }

    @Test func TimedClockStartsAtTheFirstRemovalAndPauses() {
        let Timed = Session(.Timed)
        Timed.Advance(10)
        #expect(Timed.Elapsed == 0)
        Timed.RecordRemoval(Kind: 0, Size: 3)
        Timed.Paused = true
        Timed.Advance(10)
        #expect(Timed.Elapsed == 0)
        Timed.Paused = false
        Timed.Advance(46)
        #expect(Timed.Current == .Lost)
        #expect(Timed.TimeLeft == 0)
    }

    @Test func ExpiredPiecesCountForTheGoalButNotAsTurns() {
        let Turn = Session(.Turn)
        Turn.RecordExpired(Kind: 0, Size: 1)
        #expect(Turn.Turns == 0)
        #expect(Turn.Remaining[0] == 44)
        #expect(!Turn.ClockStarted)
    }

    @Test func LaunchKeepsTheSavedBoardSettings() throws {
        let Name = "Match3Tests"
        let Store = try #require(UserDefaults(suiteName: Name))
        Store.removePersistentDomain(forName: Name)
        defer { Store.removePersistentDomain(forName: Name) }
        Store.set(7, forKey: "Width")
        Store.set(6, forKey: "Colors")
        Store.set(2, forKey: "Blockers")
        let Controller = GameController(Store: Store, Options: LaunchOptions(Arguments: []))
        #expect(Controller.Attract)
        #expect(Store.integer(forKey: "Width") == 7)
        #expect(Store.integer(forKey: "Colors") == 6)
        #expect(Store.integer(forKey: "Blockers") == 2)
    }

    @Test func GameOverEffectDefaultsToExplosionAndIsRemembered() throws {
        let Name = "Match3TestsEnd"
        let Store = try #require(UserDefaults(suiteName: Name))
        Store.removePersistentDomain(forName: Name)
        defer { Store.removePersistentDomain(forName: Name) }
        let Fresh = GameController(Store: Store, Options: LaunchOptions(Arguments: []))
        #expect(Fresh.EndEffect == .Explosion)
        Fresh.EndEffect = .MiniMeExplosion
        #expect(Store.integer(forKey: "GameOverEffect") == GameOverEffect.MiniMeExplosion.rawValue)
        let Again = GameController(Store: Store, Options: LaunchOptions(Arguments: []))
        #expect(Again.EndEffect == .MiniMeExplosion)
        #expect(Again.Board2D.GameOverEffect == .MiniMeExplosion)
    }
}
