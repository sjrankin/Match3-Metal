//
//  HUDView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import SwiftUI

/// The readouts, buttons and prompts around the board. On a wide iPhone or iPad screen they stand in a column at each side, so
/// the board can be as tall as the screen; otherwise they are along the top and bottom.
struct HUDView: View {
    /// The game being shown.
    let Controller: GameController
    /// Where the controls have ended up.
    @State private var Layout = HUDLayout()
    /// The clock and badges as measured, whether or not they are showing now.
    @State private var ReadoutsFrame = CGRect.zero

    /// Whether the controls go at the sides.
    private var Sides: Bool {
        #if os(iOS)
        Layout.IsWide
        #else
        false
        #endif
    }

    /// The readouts, titles and buttons in their places.
    var body: some View {
        ZStack {
            if Controller.HUD.ShowReadouts {
                ReadoutsView(State: Controller.HUD)
                    .onGeometryChange(for: CGRect.self) { Proxy in
                        Proxy.frame(in: .global)
                    } action: { Frame in
                        ReadoutsFrame = Frame
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            if Sides {
                VStack(alignment: .trailing) {
                    CornerButtonsView(Controller: Controller)
                    TitlesView(Level: Controller.HUD.LevelName, Status: Controller.HUD.Status, Compact: true)
                        .frame(width: Layout.PlayButton.width, alignment: .trailing)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            } else {
                TitlesView(Level: Controller.HUD.LevelName, Status: Controller.HUD.Status, Compact: false)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                CornerButtonsView(Controller: Controller)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            FrameRateView(Fps: Controller.HUD.Fps)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            BottomBarView(Controller: Controller, AtSide: Sides) { Frame in
                Layout.PlayButton = Frame
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Sides ? .bottomLeading : .bottom)
        }
        .padding()
        .onGeometryChange(for: ScreenShape.self) { Proxy in
            ScreenShape(Size: Proxy.size, Insets: Proxy.safeAreaInsets)
        } action: { Shape in
            Layout.Screen = Shape.Full
            Layout.SafeTop = Shape.Insets.top
            Layout.SafeBottom = Shape.Insets.bottom
            Layout.SafeLeading = Shape.Insets.leading
            Layout.SafeTrailing = Shape.Insets.trailing
        }
        .onChange(of: Layout, initial: true) { Report() }
        .onChange(of: ReadoutsFrame) { Report() }
        .onChange(of: Controller.HUD.ShowReadouts) { Report() }
    }

    /// Tells the game where the controls are, so the board can be framed clear of them.
    private func Report() {
        var Known = Layout
        Known.Readouts = Controller.HUD.ShowReadouts ? ReadoutsFrame : .zero
        Controller.ControlsMoved(Known)
    }
}
