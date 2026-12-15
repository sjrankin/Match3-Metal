import SwiftUI

/// The gear that opens Settings, and on a Mac the screenshot button under it. Both wait while "Replay?" is being asked.
struct CornerButtonsView: View {
    let Controller: GameController

    var body: some View {
        VStack {
            Button("Settings", systemImage: "gearshape.fill") {
                Controller.SettingsOpen = true
            }
            #if os(macOS)
            Button("Save Screenshot", systemImage: "camera.fill") {
                Controller.ScreenshotWanted = true
            }
            .help("Save a screenshot to your Pictures folder")
            #endif
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderedProminent)
        .tint(Color(white: 0.15))
        .foregroundStyle(.white)
        .font(.title)
        .disabled(Controller.ReplayPromptVisible)
    }
}
