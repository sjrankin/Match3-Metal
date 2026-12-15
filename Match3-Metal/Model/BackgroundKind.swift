/// The choices for what is behind the board. Gray is a plain color; the others are sky shaders that fill the window.
enum BackgroundKind: Int, CaseIterable, Identifiable {
    case Gray, Sky, Night, StarFlight

    var id: Int { rawValue }

    var Name: String {
        switch self {
        case .Gray: "Gray"
        case .Sky: "Sky"
        case .Night: "Night"
        case .StarFlight: "Star Flight"
        }
    }
}
