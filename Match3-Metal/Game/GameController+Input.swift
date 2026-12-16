//
//  GameController+Input.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Foundation
import simd

/// Turning taps, drags and the scroll wheel into moves of the game.
extension GameController {
    /// A press that moves more than this many points is a turn of the board, not a tap.
    private static let DragThreshold: CGFloat = 6
    private static let DoubleTapTime: TimeInterval = 0.4
    private static let DoubleTapDistance: CGFloat = 40
    private static let DragRadiansPerPoint: Float = 0.008
    private static let CameraDistances: ClosedRange<Float> = 4...60

    /// Turns the board once a press has moved far enough to be a drag.
    ///
    /// - Parameters:
    ///   - Start: Where the press began, in the view.
    ///   - Location: Where the pointer is now.
    func DragChanged(Start: CGPoint, Location: CGPoint) {
        Board2D.Hint.RecordActivity()
        if !Gesture.Dragging {
            guard hypot(Location.x - Start.x, Location.y - Start.y) > Self.DragThreshold else { return }
            Gesture.Dragging = true
            Gesture.LastLocation = Start
            AutoRotate = false
        }
        Board.RotateBy(DeltaYaw: Float(Location.x - Gesture.LastLocation.x) * Self.DragRadiansPerPoint,
                       DeltaTilt: Float(Location.y - Gesture.LastLocation.y) * Self.DragRadiansPerPoint)
        Gesture.LastLocation = Location
    }

    /// A press and release without much movement in between is a tap.
    ///
    /// - Parameters:
    ///   - Location: Where the press ended.
    ///   - ViewSize: The size of the board's view.
    func DragEnded(Location: CGPoint, ViewSize: CGSize) {
        Board2D.Hint.RecordActivity()
        if Gesture.Dragging {
            Gesture.Dragging = false
            return
        }
        Tap(At: Location, ViewSize: ViewSize)
    }

    /// A tap on the board plays it; two quick taps in the view but off the board recenter it.
    ///
    /// - Parameters:
    ///   - Location: The tapped point in the view.
    ///   - ViewSize: The size of the board's view.
    func Tap(At Location: CGPoint, ViewSize: CGSize) {
        let Ray = Scene.Ray(At: Location, ViewSize: ViewSize)
        if Board.HitsBoard(Origin: Ray.Origin, Direction: Ray.Direction) {
            Gesture.LastMiss = nil
            Board.HandleTap(Origin: Ray.Origin, Direction: Ray.Direction)
            return
        }
        let Now = Date.now
        if let Last = Gesture.LastMiss, Now.timeIntervalSince(Last.Time) <= Self.DoubleTapTime,
           hypot(Location.x - Last.Location.x, Location.y - Last.Location.y) <= Self.DoubleTapDistance {
            Gesture.LastMiss = nil
            Recenter()
        } else {
            Gesture.LastMiss = (Now, Location)
        }
    }

    /// Positive steps zoom in, negative ones out.
    ///
    /// - Parameter Steps: Positive to zoom in, negative to zoom out.
    func Zoom(Steps: Float) {
        Board2D.Hint.RecordActivity()
        let Factor = Steps > 0 ? pow(0.93, Steps) : pow(1.07, -Steps)
        CameraDistance = min(max(CameraDistance * Factor, Self.CameraDistances.lowerBound), Self.CameraDistances.upperBound)
        PlaceCamera()
    }
}
