//
//  MeshKey.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

/// Which mesh an instance draws. Meshes are built once, when first wanted.
enum MeshKey: Hashable {
    case Cube, Sphere, Cone, Cylinder, RoundedCube
    /// The twelve edges of a cube as bars (`Shell` is its black edge).
    case Wireframe(Shell: Bool)
    /// A cube reaching out to the cell's edge on the joined sides (`Shell` is its black edge).
    case JoinedCube(Mask: Int, Shell: Bool)
    case JoinedCylinder(Mask: Int, Shell: Bool)
    /// The rod between two joined spheres: a cylinder one cell long.
    case Rod
    case Egg
    /// One of the flat-faced solids (see `Polyhedron`).
    case Solid(BlockShape)
    /// A ring facing the viewer (`Shell` is its black edge).
    case Torus(Shell: Bool)
    case ShardSquare, ShardTriangle
    /// The checkerboard floor.
    case Floor
    /// A unit square facing +z.
    case Quad
}
