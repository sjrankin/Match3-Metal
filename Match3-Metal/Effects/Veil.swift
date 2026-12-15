import simd

/// The Malicious veil: one flat sheet in front of the whole set of pieces that works like a colored filter. It multiplies what is
/// behind it by the filter color, chosen so the hidden piece color comes out nearly black.
final class Veil {
    static let AnimationTime: Float = 0.5
    private static let SheetGap: Float = 0.3
    private static let EdgeMargin: Float = 0.6
    private static let CubeStandOff: Float = 1.05
    private static let CubeMargin: Float = 0.4

    /// sRGB.
    let Filter: SIMD3<Float>
    private var Amount: Float = 0
    private(set) var Lifting = false

    init(Hidden: SIMD3<Float>) {
        Filter = Self.FilterColor(Hidden)
    }

    /// The complement of `Hidden`, scaled so the brightest channel is full. (A color with next to no hue is just dimmed.)
    static func FilterColor(_ Hidden: SIMD3<Float>) -> SIMD3<Float> {
        if Hidden.max() - Hidden.min() < 0.2 { return [0.4, 0.45, 0.5] }
        let Inverse = SIMD3<Float>.one - Hidden
        return Inverse / max(Inverse.max(), 0.001)
    }

    var IsGone: Bool { Lifting && Amount <= 0 }

    func Lift() {
        Lifting = true
    }

    func Advance(_ Delta: Float) {
        Amount = min(max(Amount + (Lifting ? -Delta : Delta) / Self.AnimationTime, 0), 1)
    }

    private var CurrentColor: SIMD4<Float> {
        let Eased = 0.5 - 0.5 * cos(.pi * Amount)
        return SIMD4(SIMD3<Float>.one.Mixed(Filter, Eased).Linear, 1)
    }

    /// In front of the face of a 2D board `Size` across, so it turns and foreshortens with the board.
    func Draw(Board: simd_float4x4, Size: SIMD2<Float>, Into List: inout RenderList) {
        let Model = Board * simd_float4x4(Position: [0, 0, Looks.BlockSize / 2 + Self.SheetGap],
                                          Scale: [Size.x + Self.EdgeMargin * 2, Size.y + Self.EdgeMargin * 2, 1])
        List.Veils.append(MeshInstance(Model: Model, Color: CurrentColor))
    }

    /// A camera-facing sheet in front of a cube, just large enough to cover its outline from the camera.
    func Draw(Cube: simd_float4x4, HalfExtents: SIMD3<Float>, Radius: Float, Camera: SIMD3<Float>, CameraUp: SIMD3<Float>,
              Into List: inout RenderList) {
        let Middle = Cube.Translation
        let ToEye = simd_normalize(Camera - Middle)
        let Origin = Middle + ToEye * Radius * Self.CubeStandOff
        let Right = simd_normalize(simd_cross(CameraUp, ToEye))
        let Up = simd_cross(ToEye, Right)
        var Low = SIMD2<Float>(repeating: .infinity)
        var High = SIMD2<Float>(repeating: -.infinity)
        for Corner in 0..<8 {
            let Local = SIMD3<Float>(Corner & 1 != 0 ? HalfExtents.x : -HalfExtents.x,
                                     Corner & 2 != 0 ? HalfExtents.y : -HalfExtents.y,
                                     Corner & 4 != 0 ? HalfExtents.z : -HalfExtents.z)
            let Ray = Cube.TransformPoint(Local) - Camera
            let Along = simd_dot(Origin - Camera, -ToEye)
            let Hit = Camera + Ray * (Along / max(simd_dot(Ray, -ToEye), 0.001)) - Origin
            let Point = SIMD2<Float>(simd_dot(Hit, Right), simd_dot(Hit, Up))
            Low = simd_min(Low, Point)
            High = simd_max(High, Point)
        }
        Low -= SIMD2(repeating: Self.CubeMargin)
        High += SIMD2(repeating: Self.CubeMargin)
        let Center = (Low + High) / 2
        let Size = High - Low
        let Position = Origin + Right * Center.x + Up * Center.y
        let Model = simd_float4x4(columns: (SIMD4(Right * Size.x, 0), SIMD4(Up * Size.y, 0), SIMD4(ToEye, 0), SIMD4(Position, 1)))
        List.Veils.append(MeshInstance(Model: Model, Color: CurrentColor))
    }
}
