import SwiftUI

struct SceneSettingsSection: View {
    let Controller: GameController

    var body: some View {
        @Bindable var Controller = Controller
        Section("Scene") {
            Picker("Background", selection: $Controller.Background) {
                ForEach(BackgroundKind.allCases) { Kind in
                    Text(Kind.Name).tag(Kind)
                }
            }
        }
    }
}
