//
//  TourFlightTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct TourFlightTests {
    private let Tour = TourFlight(Middle: [0, 7, 0], Distance: 30, Elevation: 0.29, Radius: 9)

    /// The tour sets off from the normal camera.
    @Test func StartsAtTheNormalView() {
        let View = Tour.View(At: 0)
        #expect(simd_distance(View.Eye, [0, 7 + 30 * sin(0.29), 30 * cos(0.29)]) < 0.001)
        #expect(View.Target == [0, 7, 0])
    }

    /// It goes inside the board, stays off the floor and always has something to look toward.
    @Test func FliesInsideAboveTheFloor() {
        #expect(simd_distance(Tour.View(At: TourFlight.DiveTime / 2).Eye, Tour.Middle) < Tour.Radius / 2)
        for Step in 0..<3000 {
            let View = Tour.View(At: Float(Step) / 10)
            #expect(View.Eye.y >= TourFlight.FloorClearance)
            #expect(simd_distance(View.Eye, View.Target) > 1)
        }
    }
}
