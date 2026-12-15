import SwiftUI

/// The board, drawn with Metal.
struct MetalView {
    let Controller: GameController

    private func MakeView() -> MetalLayerView {
        let View = MetalLayerView(frame: .zero)
        View.Controller = Controller
        return View
    }
}

#if os(macOS)
extension MetalView: NSViewRepresentable {
    func makeNSView(context: Context) -> MetalLayerView { MakeView() }
    func updateNSView(_ View: MetalLayerView, context: Context) {}
}
#else
extension MetalView: UIViewRepresentable {
    func makeUIView(context: Context) -> MetalLayerView { MakeView() }
    func updateUIView(_ View: MetalLayerView, context: Context) {}
}
#endif
