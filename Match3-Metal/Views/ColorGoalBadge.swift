import SwiftUI

/// One color of the goal: a circle in that color with the number of pieces still to remove inside it, or a checkmark once there
/// are none left.
struct ColorGoalBadge: View {
    let Goal: GoalStatus
    @ScaledMetric(relativeTo: .largeTitle) private var Diameter = 72.0

    var body: some View {
        Circle()
            .fill(Color(Piece: Goal.Kind))
            .stroke(.black.opacity(0.55), lineWidth: 3)
            .frame(width: Diameter, height: Diameter)
            .overlay {
                if Goal.Remaining > 0 {
                    Text(Goal.Remaining, format: .number)
                        .font(.largeTitle)
                        .monospacedDigit()
                        .minimumScaleFactor(0.5)
                } else {
                    Image(systemName: "checkmark")
                        .font(.largeTitle)
                        .bold()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Color \(Goal.Kind + 1): \(Goal.Remaining) pieces to go")
    }
}
