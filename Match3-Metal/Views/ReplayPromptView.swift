import SwiftUI

/// "Replay?  Yes  No", shown after a level is failed.
struct ReplayPromptView: View {
    let Controller: GameController

    var body: some View {
        HStack {
            Text("Replay?")
                .foregroundStyle(.white)
            Button("Yes") {
                Controller.AnswerReplay(true)
            }
            Button("No") {
                Controller.AnswerReplay(false)
            }
            .tint(Color(white: 0.35))
        }
        .padding()
        .background(Color(red: 0.13, green: 0.14, blue: 0.17).opacity(0.92), in: .rect(cornerRadius: 16))
    }
}
