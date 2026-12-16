//
//  BotPlayer.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// The difficulty test's bot: it always takes the largest group of a color the goal still needs - the same group the hint suggests -
/// or, when none of those can be played, the largest group of any color, and shuffles when nothing can be played.
extension LevelDefinition {
    /// A trial that has not reached the goal by now stops and counts as this many turns.
    static let TurnCap = 300

    /// One game by the bot: the turns it took to reach the goal (`TurnCap` if it never did).
    func PlayOnce() -> Int {
        let Model = BoardModel(Width: Dimensions.x, Height: Dimensions.y, ColorCount: ColorCount, BlockerCount: PresetBlockers.count,
                               PresetBlockers: PresetBlockers, PresetGaps: PresetGaps, PresetPieces: PresetPieces, Flow: Flow)
        var Remaining: [Int: Int] = [:]
        for Goal in ColorGoals {
            Remaining[Goal.Kind, default: 0] += Goal.Count
        }
        var Turns = 0
        var Shuffles = 0
        while Turns < Self.TurnCap && !Remaining.values.allSatisfy({ $0 <= 0 }) {
            if !Model.HasPlayableGroup {
                // Nothing to play: shuffle (no turn used); a board that cannot be made playable gives up.
                Shuffles += 1
                if Shuffles > Self.TurnCap { break }
                Model.Shuffle()
                continue
            }
            let Wanted = Remaining.filter { $0.value > 0 }.map(\.key)
            let Group = Model.LargestGroup(Wanted: Wanted)
            guard let First = Group.first, let Kind = Model.GetPiece(First)?.Kind else { break }
            Model.Remove(Group)
            Turns += 1
            if let Left = Remaining[Kind] { Remaining[Kind] = max(Left - Group.count, 0) }
            for Entry in Model.LastExpired {
                if let Left = Remaining[Entry.Piece.Kind] { Remaining[Entry.Piece.Kind] = max(Left - 1, 0) }
            }
            Model.Drop()
        }
        return Remaining.values.allSatisfy { $0 <= 0 } ? Turns : Self.TurnCap
    }
}
