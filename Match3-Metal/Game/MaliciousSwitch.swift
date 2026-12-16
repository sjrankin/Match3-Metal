//
//  MaliciousSwitch.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// The Settings > Malicious switches, which make the game harder for the player.
enum MaliciousSwitch: Int, CaseIterable, Identifiable {
    case Light, Blockers, Veil, Turn, Swap, Fade, White

    /// Identifies the switch.
    var id: Int { rawValue }

    /// The name each is saved under.
    var Key: String {
        "Malicious\(self)"
    }

    /// The switch's label in Settings.
    var Title: String {
        switch self {
        case .Light: "Spin the light around the board (15 s a turn)"
        case .Blockers: "Move the Blockers after every group (2D)"
        case .Veil: "Hide one color behind a filter veil (every 20 s, for 10 s)"
        case .Turn: "Turn the board 45\u{00B0} and lock it"
        case .Swap: "Swap the groups' colors (pick the group by its real color)"
        case .Fade: "Drain the colors (nearly gray)"
        case .White: "Draw every piece white (work out the groups)"
        }
    }
}
