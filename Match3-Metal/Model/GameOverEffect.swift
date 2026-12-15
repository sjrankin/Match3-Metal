/// How a board is blown apart when a game ends. New ones go on the end, so a remembered choice keeps meaning the same thing.
enum GameOverEffect: Int, CaseIterable, Identifiable {
    case Explosion, MiniMeExplosion

    var id: Int { rawValue }

    var Name: String {
        switch self {
        case .Explosion: "Explosion"
        case .MiniMeExplosion: "Mini Me Explosion"
        }
    }
}
