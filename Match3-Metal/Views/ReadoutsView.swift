import SwiftUI

/// The clock with the goal's color badges under it.
struct ReadoutsView: View {
    let State: HUDState

    var body: some View {
        VStack(alignment: .leading) {
            if !State.ClockTitle.isEmpty {
                Text(State.ClockTitle)
                Text(State.ClockText)
                    .font(.largeTitle)
                    .monospacedDigit()
            }
            ForEach(State.Goals) { Goal in
                ColorGoalBadge(Goal: Goal)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 2)
        .allowsHitTesting(false)
    }
}
