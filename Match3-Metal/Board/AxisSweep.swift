/// One slow turn of the cube about one axis in Attract Mode: a random angle over a random time, eased at both ends.
struct AxisSweep {
    let Delta: Float
    let Duration: Float
    var Elapsed: Float = 0
    var Applied: Float = 0

    static func Random() -> AxisSweep {
        let Direction: Float = Bool.random() ? 1 : -1
        return AxisSweep(Delta: Direction * .random(in: 0.5...1.5), Duration: .random(in: 6...14))
    }

    /// The turn to add for this frame.
    mutating func Step(_ Seconds: Float) -> Float {
        Elapsed += Seconds
        let Progress = min(max(Elapsed / Duration, 0), 1)
        let Eased = Progress * Progress * (3 - 2 * Progress) * Delta
        let Turn = Eased - Applied
        Applied = Eased
        return Turn
    }

    var IsDone: Bool { Elapsed >= Duration }
}
