//
//  Array+TimedPath.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

extension Array where Element == SIMD3<Float> {
    /// Where something following these points is at `Time`, when it reaches each at its arrival time and takes `StepTime` to get
    /// there from the one before. Until it is time to set off again, it waits where it is.
    ///
    /// - Parameters:
    ///   - Time: Seconds since the move began.
    ///   - Arrivals: When each point is reached; one for each point, rising.
    ///   - StepTime: How long each step takes.
    func Position(At Time: Float, Arrivals: [Float], StepTime: Float) -> SIMD3<Float> {
        guard let Next = indices.dropFirst().first(where: { Time < Arrivals[$0] }) else { return last ?? .zero }
        let Within = StepTime > 0 ? Swift.min(Swift.max((Time - (Arrivals[Next] - StepTime)) / StepTime, 0), 1) : 0
        return self[Next - 1] + (self[Next] - self[Next - 1]) * Within
    }
}
