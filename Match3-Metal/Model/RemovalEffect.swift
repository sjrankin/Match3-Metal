/// How removed pieces leave. New ones go on the end, so a remembered choice keeps meaning the same thing.
enum RemovalEffect: Int, CaseIterable, Identifiable {
    case FlyAway, MiniMe, Explode, Disappear, SpinShrink, SpinVanish, Smoke, GlowingHot

    var id: Int { rawValue }

    var Name: String {
        switch self {
        case .FlyAway: "Fly Away"
        case .MiniMe: "Mini Me"
        case .Explode: "Explode"
        case .Disappear: "Disappear"
        case .SpinShrink: "Spin and Shrink"
        case .SpinVanish: "Spin then Vanish"
        case .Smoke: "Puff of Smoke"
        case .GlowingHot: "Glowing Hot"
        }
    }
}
