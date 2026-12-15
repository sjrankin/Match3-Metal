import Foundation

/// Easing curves for timed changes.
enum Easing {
    case Linear, QuadIn, QuadInOut, SineInOut, BackOut

    func Apply(_ T: Float) -> Float {
        switch self {
        case .Linear:
            return T
        case .QuadIn:
            return T * T
        case .QuadInOut:
            return T < 0.5 ? 2 * T * T : 1 - 2 * (1 - T) * (1 - T)
        case .SineInOut:
            return 0.5 - 0.5 * cos(.pi * T)
        case .BackOut:
            let K: Float = 1.70158
            let U = T - 1
            return 1 + (K + 1) * U * U * U + K * U * U
        }
    }
}

/// Timed work driven by the game's own clock: tweens, delayed actions and waits. `Clear` forgets everything, so work belonging to a
/// replaced game never runs.
final class Animator {
    private struct Job {
        var Elapsed = 0.0
        let Delay: Double
        let Duration: Double
        let Ease: Easing
        let Step: ((Float) -> Void)?
        /// For a wait: finish early once this is true.
        let Ready: (() -> Bool)?
        let Done: (() -> Void)?
    }

    private var Jobs: [Job] = []
    private var Generation = 0

    /// Calls `Step` with 0...1 (eased) over `Duration` seconds, after `Delay`, then `Done`.
    func Run(_ Duration: Double, Delay: Double = 0, Ease: Easing = .Linear, Step: @escaping (Float) -> Void, Done: (() -> Void)? = nil) {
        Jobs.append(Job(Delay: Delay, Duration: max(Duration, 0.0001), Ease: Ease, Step: Step, Ready: nil, Done: Done))
    }

    func After(_ Seconds: Double, _ Done: @escaping () -> Void) {
        Jobs.append(Job(Delay: 0, Duration: max(Seconds, 0.0001), Ease: .Linear, Step: nil, Ready: nil, Done: Done))
    }

    /// Calls `Done` once `Ready` is true, or after `Timeout` seconds.
    func Wait(Timeout: Double, Ready: @escaping () -> Bool, _ Done: @escaping () -> Void) {
        Jobs.append(Job(Delay: 0, Duration: Timeout, Ease: .Linear, Step: nil, Ready: Ready, Done: Done))
    }

    func Clear() {
        Jobs.removeAll()
        Generation += 1
    }

    func Tick(_ Delta: Double) {
        let Running = Jobs
        Jobs.removeAll()
        let Current = Generation
        var Kept: [Job] = []
        for var Item in Running {
            Item.Elapsed += Delta
            let Since = Item.Elapsed - Item.Delay
            if Since < 0 {
                Kept.append(Item)
                continue
            }
            let Progress = min(Since / Item.Duration, 1)
            Item.Step?(Item.Ease.Apply(Float(Progress)))
            if Progress >= 1 || Item.Ready?() == true {
                Item.Done?()
            } else {
                Kept.append(Item)
            }
            // Something finished by starting a new game: the rest belonged to the old one.
            if Generation != Current { return }
        }
        // Jobs started while running go after the ones still going.
        Jobs = Kept + Jobs
    }
}
