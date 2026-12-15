import SwiftUI

struct PiecesSettingsSection: View {
    let Controller: GameController

    var body: some View {
        @Bindable var Controller = Controller
        Section("Pieces") {
            Picker("Block Shape", selection: $Controller.Shape) {
                ForEach(BlockShape.allCases) { Shape in
                    Text(Shape.Name).tag(Shape)
                }
            }
            Toggle("Specular (glossy pieces)", isOn: $Controller.Specular)
            Toggle("Metallic (pieces look like polished metal)", isOn: $Controller.Metallic)
        }
    }
}
