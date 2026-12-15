import SwiftUI

/// The board with the controls over it.
struct ContentView: View {
    @State private var Controller = GameController()

    var body: some View {
        ZStack {
            BoardAreaView(Controller: Controller)
            HUDView(Controller: Controller)
            if Controller.SettingsOpen {
                SettingsOverlayView(Controller: Controller)
            }
            if Controller.Difficulty.Visible {
                DifficultyOverlayView(Controller: Controller)
            }
        }
        .preferredColorScheme(.dark)
    }
}
