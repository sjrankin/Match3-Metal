import SwiftUI

/// The level's name and the status line, centered at the top.
struct TitlesView: View {
    let Level: String
    let Status: String

    var body: some View {
        VStack {
            Text(Level)
                .font(.title)
            Text(Status)
                .font(.largeTitle)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .shadow(color: .black, radius: 2)
        .allowsHitTesting(false)
    }
}
