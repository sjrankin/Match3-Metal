import SwiftUI

/// The readouts, buttons and prompts around the board.
struct HUDView: View {
    let Controller: GameController

    var body: some View {
        ZStack {
            if Controller.HUD.ShowReadouts {
                ReadoutsView(State: Controller.HUD)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            TitlesView(Level: Controller.HUD.LevelName, Status: Controller.HUD.Status)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            CornerButtonsView(Controller: Controller)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            FrameRateView(Fps: Controller.HUD.Fps)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            BottomBarView(Controller: Controller)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .padding()
    }
}
