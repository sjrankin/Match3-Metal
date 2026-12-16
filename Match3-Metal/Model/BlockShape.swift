//
//  BlockShape.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// The piece shapes. New shapes go on the end, so a remembered shape keeps meaning the same thing.
enum BlockShape: Int, CaseIterable, Identifiable {
    case Cube, Sphere, Cone, Cylinder, Glow, RoundedCube, JoinedCubes, JoinedSpheres, JoinedCylinders, JoinedGlow, Wireframe

    /// Identifies the shape.
    var id: Int { rawValue }

    /// The name shown in Settings.
    var Name: String {
        switch self {
        case .Cube: "Cube"
        case .Sphere: "Sphere"
        case .Cone: "Cone"
        case .Cylinder: "Cylinder"
        case .Glow: "Glow"
        case .RoundedCube: "Rounded Cube"
        case .JoinedCubes: "Joined Cubes"
        case .JoinedSpheres: "Joined Spheres"
        case .JoinedCylinders: "Joined Cylinders"
        case .JoinedGlow: "Joined Glow"
        case .Wireframe: "Wireframe"
        }
    }

    /// Whether the shape is one of the cube-like ones, which stop spinning the moment they touch something.
    var IsCubeLike: Bool {
        self == .Cube || self == .RoundedCube || self == .JoinedCubes || self == .Wireframe
    }

    /// Whether same-colored neighbors are joined.
    var IsJoined: Bool {
        self == .JoinedCubes || self == .JoinedSpheres || self == .JoinedCylinders || self == .JoinedGlow
    }

    /// Whether the shape is one of the glowing lights.
    var IsGlow: Bool {
        self == .Glow || self == .JoinedGlow
    }
}
