/// How the player plays a game: Zen has no limits, Timed gives a level a set time, Turn a set number of turns.
enum GameMode: Int, CaseIterable, Identifiable {
    case Zen, Timed, Turn

    static let Default = GameMode.Zen

    var id: Int { rawValue }

    var Name: String {
        switch self {
        case .Zen: "Zen"
        case .Timed: "Timed"
        case .Turn: "Turn"
        }
    }
}
