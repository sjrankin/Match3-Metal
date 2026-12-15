import simd

/// A push out of something solid: the way out, and how far.
struct Contact {
    let Normal: SIMD3<Float>
    let Depth: Float
}

/// The solid things standing on a board, which flying pieces bounce off.
protocol StaticCollider: AnyObject {
    /// How a ball of radius `Radius` at `Point` (world space) overlaps a standing piece, if it does.
    func Penetration(_ Point: SIMD3<Float>, Radius: Float) -> Contact?
    /// Called once a frame before the flying pieces are moved, to work out what is the same for every test that frame.
    func PrepareCollision()
    /// Changes whenever the board has been turned or moved, or a piece has come or gone: pieces lying still must then look again.
    var CollisionEpoch: Int { get }
    /// Whether a piece of the board is sliding or falling within `Margin` of `Point`.
    func MovesNear(_ Point: SIMD3<Float>, Margin: Float) -> Bool
    /// Whether something within `Margin` of `Point` could touch the board at all: a cheap test before the many exact ones.
    func MayReach(_ Point: SIMD3<Float>, Margin: Float) -> Bool
}

extension StaticCollider {
    var CollisionEpoch: Int { 0 }
    func MovesNear(_ Point: SIMD3<Float>, Margin: Float) -> Bool { false }
    func PrepareCollision() {}
    func MayReach(_ Point: SIMD3<Float>, Margin: Float) -> Bool { true }
}

extension Contact {
    /// The overlap of a ball with a box of half size `Half` centered on the origin, in the box's own space.
    static func Box(_ Local: SIMD3<Float>, Radius: Float, Half: Float) -> Contact? {
        let Grown = Half + Radius
        let Inside = SIMD3<Float>(repeating: Grown) - simd_abs(Local)
        guard Inside.x > 0, Inside.y > 0, Inside.z > 0 else { return nil }
        if Inside.x <= Inside.y && Inside.x <= Inside.z {
            return Contact(Normal: [Local.x < 0 ? -1 : 1, 0, 0], Depth: Inside.x)
        }
        if Inside.y <= Inside.z {
            return Contact(Normal: [0, Local.y < 0 ? -1 : 1, 0], Depth: Inside.y)
        }
        return Contact(Normal: [0, 0, Local.z < 0 ? -1 : 1], Depth: Inside.z)
    }

    /// Keeps the deeper of the two overlaps in `Best`.
    static func Keep(_ Best: inout Contact?, _ Hit: Contact?) {
        if let Hit, Hit.Depth > (Best?.Depth ?? 0) { Best = Hit }
    }


    static func Ball(_ Local: SIMD3<Float>, Radius: Float, Size: Float) -> Contact? {
        let Distance = simd_length(Local)
        let Depth = Radius + Size - Distance
        guard Depth > 0 else { return nil }
        return Contact(Normal: Distance > 0.0001 ? Local / Distance : [0, 1, 0], Depth: Depth)
    }
}
