//
//  Match3_MetalApp.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import SwiftUI

@main
struct Match3_MetalApp: App {
    /// The app's one window.
    var body: some Scene {
        #if os(macOS)
        // A single `Window`, unlike a `WindowGroup`, quits the app when it is closed.
        Window("Match3-Metal", id: "Main") {
            ContentView()
        }
        #else
        WindowGroup {
            ContentView()
        }
        #endif
    }
}
