//
//  BoardAreaView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import SwiftUI

/// The Metal board, filling the window, with its taps and drags.
struct BoardAreaView: View {
    /// The game being shown.
    let Controller: GameController
    @State private var Size = CGSize.zero

    /// The Metal view with its gestures.
    var body: some View {
        MetalView(Controller: Controller)
            .onGeometryChange(for: CGSize.self) { Proxy in
                Proxy.size
            } action: { NewSize in
                Size = NewSize
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { Value in
                        Controller.DragChanged(Start: Value.startLocation, Location: Value.location)
                    }
                    .onEnded { Value in
                        Controller.DragEnded(Location: Value.location, ViewSize: Size)
                    }
            )
            .ignoresSafeArea()
    }
}
