import SwiftUI

struct PerformanceSettingsSection: View {
    let Controller: GameController

    var body: some View {
        @Bindable var Controller = Controller
        Section {
            Picker("Frame Rate Limit", selection: $Controller.FrameRate) {
                ForEach(GameController.FrameRateLimits, id: \.self) { Limit in
                    if Limit == 0 {
                        Text("No Limit").tag(Limit)
                    } else {
                        Text("\(Limit) per second").tag(Limit)
                    }
                }
            }
        } header: {
            Text("Performance")
        } footer: {
            Text("A lower limit keeps a phone or tablet cooler and saves battery.")
        }
    }
}
