import SwiftUI

/// Switches that make the game harder for the player.
struct MaliciousSettingsSection: View {
    let Controller: GameController

    var body: some View {
        Section("Malicious") {
            ForEach(MaliciousSwitch.allCases) { Switch in
                Toggle(Switch.Title, isOn: Binding {
                    Controller.Malicious.contains(Switch)
                } set: {
                    Controller.SetMalicious(Switch, $0)
                })
            }
        }
    }
}
