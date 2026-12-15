import SwiftUI

extension Color {
    /// The real color of a piece group. (The goal badges keep it even while the Malicious color switches are on.)
    init(Piece Kind: Int) {
        let Value = Looks.Palette[Kind]
        self.init(red: Double(Value.x), green: Double(Value.y), blue: Double(Value.z))
    }
}
