//
//  NearestGroupTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import Testing
@testable import Match3_Metal

@MainActor
struct NearestGroupTests {
    private let Far = [CubeCell(0, 0, 0), CubeCell(1, 0, 0), CubeCell(2, 0, 0)]
    private let Near = [CubeCell(0, 0, 5), CubeCell(1, 0, 5), CubeCell(2, 0, 5)]

    /// The group closest to the viewer is taken, whatever order the groups come in.
    @Test func TheNearestGroupWins() {
        let Distance: (CubeCell) -> Float? = { Float(10 - $0.z) }
        #expect([Far, Near].Nearest(Distance) == Near)
        #expect([Near, Far].Nearest(Distance) == Near)
    }

    /// A group out of view is passed over, and with none in view there is no choice to make.
    @Test func HiddenGroupsArePassedOver() {
        #expect([Near, Far].Nearest { $0.z == 0 ? 10 : nil } == Far)
        #expect([Near, Far].Nearest { _ in nil } == nil)
    }
}
