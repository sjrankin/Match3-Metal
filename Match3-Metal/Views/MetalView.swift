//
//  MetalView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import SwiftUI

/// The board, drawn with Metal.
struct MetalView {
    /// The game drawn.
    let Controller: GameController

    /// Creates the view and connects it to the game.
    private func MakeView() -> MetalLayerView {
        let View = MetalLayerView(frame: .zero)
        View.Controller = Controller
        return View
    }
}

#if os(macOS)
extension MetalView: NSViewRepresentable {
    /// Creates the macOS view.
    ///
    /// - Parameter context: What SwiftUI knows about the view's surroundings.
    func makeNSView(context: Context) -> MetalLayerView { MakeView() }
    /// Nothing to update: the view reads the game each frame.
    ///
    /// - Parameters:
    ///   - View: The view to update.
    ///   - context: What SwiftUI knows about the view's surroundings.
    func updateNSView(_ View: MetalLayerView, context: Context) {}
}
#else
extension MetalView: UIViewRepresentable {
    /// Creates the iOS view.
    ///
    /// - Parameter context: What SwiftUI knows about the view's surroundings.
    func makeUIView(context: Context) -> MetalLayerView { MakeView() }
    /// Nothing to update: the view reads the game each frame.
    ///
    /// - Parameters:
    ///   - View: The view to update.
    ///   - context: What SwiftUI knows about the view's surroundings.
    func updateUIView(_ View: MetalLayerView, context: Context) {}
}
#endif
