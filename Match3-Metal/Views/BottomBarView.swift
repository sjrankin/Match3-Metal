import SwiftUI

/// Play, Next Level, or the "Replay?" question, near the bottom of the window.
struct BottomBarView: View {
    let Controller: GameController

    var body: some View {
        VStack {
            if Controller.ReplayPromptVisible {
                ReplayPromptView(Controller: Controller)
            } else if Controller.HUD.ShowPlay {
                Button("Play", action: Controller.Play)
            } else if Controller.HUD.ShowNext {
                Button("Next Level", action: Controller.NextLevel)
            }
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.extraLarge)
        .font(.largeTitle)
    }
}
