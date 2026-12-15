import simd

/// The idle hint: after `Delay` seconds with no player input - and not in Attract Mode, and not while the board is busy - the
/// largest playable group is painted with a pattern in black and the group's color, with no lighting. Any tap on a piece clears it.
struct IdleHint {
    static let Delay: Float = 20
    static let SphereSpinRate: Float = 1

    private var IdleTime: Float = 0
    private(set) var Hinted: [PieceNode] = []

    var IsShowing: Bool { !Hinted.isEmpty }

    /// The player did something: restart the idle clock. A hint already showing stays.
    mutating func RecordActivity() {
        IdleTime = 0
    }

    /// Advances the clock and spins hinted spheres. `Allowed` is false while something makes a hint pointless. Returns true when a
    /// hint is due.
    mutating func Tick(_ Delta: Float, Allowed: Bool, Shape: BlockShape) -> Bool {
        // Spheres and plain cylinders spin; a joined shape would swing its joins out of place.
        if Shape == .Sphere || Shape == .Cylinder {
            let Turn = simd_quatf(angle: Self.SphereSpinRate * Delta, axis: [0, 1, 0])
            for Node in Hinted {
                Node.Rotation = Node.Rotation * Turn
            }
        }
        if !Allowed {
            IdleTime = 0
            Clear()
            return false
        }
        if IsShowing { return false }
        IdleTime += Delta
        return IdleTime >= Self.Delay
    }

    mutating func Show(_ Nodes: [PieceNode]) {
        for Node in Nodes {
            Node.Hinted = true
        }
        Hinted = Nodes
    }

    mutating func Clear() {
        for Node in Hinted {
            Node.Hinted = false
            Node.Rotation = .Identity
        }
        Hinted = []
    }

    mutating func Dismiss() {
        IdleTime = 0
        Clear()
    }
}
