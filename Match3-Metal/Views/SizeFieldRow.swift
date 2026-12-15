import SwiftUI

/// A whole number with buttons to raise and lower it.
struct SizeFieldRow: View {
    let Title: String
    @Binding var Value: Int
    let Range: ClosedRange<Int>

    var body: some View {
        Stepper(value: $Value, in: Range) {
            LabeledContent(Title) {
                Text(Value, format: .number)
                    .monospacedDigit()
            }
        }
    }
}
