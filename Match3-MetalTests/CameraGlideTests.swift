//
//  CameraGlideTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import Foundation
import simd
import Testing
@testable import Match3_Metal

@MainActor
struct CameraGlideTests {
    /// The glide starts where the camera was, is on its way at half time and has arrived after a second and a half.
    @Test func TakesASecondAndAHalf() {
        var Glide = CameraGlide(FromEye: [10, 0, 0], FromTarget: .zero)
        #expect(Glide.View(Toward: [0, 0, 20], .zero).Eye == [10, 0, 0])
        Glide.Advance(0.75)
        #expect(simd_distance(Glide.View(Toward: [0, 0, 20], .zero).Eye, [5, 0, 10]) < 0.001)
        #expect(!Glide.IsDone)
        Glide.Advance(0.75)
        #expect(Glide.IsDone)
        #expect(Glide.View(Toward: [0, 0, 20], .zero).Eye == [0, 0, 20])
    }

    /// Ending the demo does not move the camera at once.
    @Test func LeavingTheDemoDoesNotJump() throws {
        let Store = try #require(UserDefaults(suiteName: "CameraGlideTests"))
        let Controller = GameController(Store: Store, Options: LaunchOptions(Arguments: []))
        Controller.ToggleTour()
        for Frame in 0..<400 { _ = Controller.Step(Double(Frame) / 40) }
        let Before = Controller.Scene.Eye
        Controller.Attract = false
        #expect(simd_distance(Controller.Scene.Eye, Before) < 0.001)
    }
}
