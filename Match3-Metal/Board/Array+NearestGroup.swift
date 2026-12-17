//
//  Array+NearestGroup.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/17/26.
//

extension Array where Element == [CubeCell] {
    /// The group with the piece nearest the viewer, the larger of two that are equally near; nil when no group has a piece in view.
    ///
    /// - Parameter Distance: How far a cell's piece is from the viewer, or nil if it cannot be seen.
    func Nearest(_ Distance: (CubeCell) -> Float?) -> [CubeCell]? {
        var Best: (Group: [CubeCell], Near: Float)?
        for Group in self {
            guard let Near = Group.compactMap(Distance).min() else { continue }
            if let Old = Best, Old.Near < Near || (Old.Near == Near && Old.Group.count >= Group.count) { continue }
            Best = (Group, Near)
        }
        return Best?.Group
    }
}
