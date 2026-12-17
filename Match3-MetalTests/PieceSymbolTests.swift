//
//  PieceSymbolTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/17/26.
//

import simd
import Testing
@testable import Match3_Metal

@MainActor
struct PieceSymbolTests {
    /// Pieces with symbols on, in `Shape`.
    ///
    /// - Parameter Shape: The piece shape.
    private func Marked(_ Shape: BlockShape = .Cube) -> Looks {
        let Styles = Looks()
        Styles.CurrentShape = Shape
        Styles.Symbols = true
        return Styles
    }

    @Test func EveryColorHasItsOwnSymbol() {
        #expect(PieceSymbol.allCases.count == Looks.Palette.count)
        #expect(Set(PieceSymbol.allCases.map(\.SystemImage)).count == Looks.Palette.count)
    }

    @Test func SymbolsFollowTheShownColor() {
        let Styles = Marked()
        #expect(Styles.ShownSymbol(2) == .Square)
        Styles.Scrambled = true
        Styles.Reshuffle(Groups: 4)
        for Kind in 0..<4 {
            #expect(Styles.ShownSymbol(Kind) == PieceSymbol(rawValue: Styles.Order[Kind]))
        }
        Styles.AllWhite = true
        #expect(Styles.ShownSymbol(0) == nil)
        Styles.AllWhite = false
        Styles.Faded = true
        #expect(Styles.ShownSymbol(0) == nil)
        Styles.Faded = false
        Styles.Symbols = false
        #expect(Styles.ShownSymbol(0) == nil)
    }

    @Test func SpheresAndTheirRodsCarryTheSymbol() {
        var List = RenderList()
        Marked(.JoinedSpheres).Draw(Kind: 1, Model: matrix_identity_float4x4, JoinMask: 1, BridgeBits: 1, Into: &List)
        #expect(List.Opaque[.Sphere]?.first?.Emission.w == 2)
        #expect(List.Opaque[.Rod]?.first?.Emission.w == 2)
        #expect(List.Opaque[.Sphere]?.first?.Pattern.w == Looks.SphereMark)
        #expect(List.Opaque[.Rod]?.first?.Pattern.w == Looks.RodMark)
        #expect(List.SymbolSprites.isEmpty)
    }

    @Test func CountingPiecesMoveTheSymbolAside() {
        var List = RenderList()
        Marked().Draw(Kind: 0, Model: matrix_identity_float4x4, Counting: true, Into: &List)
        #expect(List.Opaque[.Cube]?.first?.Emission.w == -1)
    }

    @Test(arguments: [BlockShape.Wireframe, .Glow, .JoinedGlow])
    func ShapesWithoutFacesGetAFloatingSymbol(Shape: BlockShape) {
        var List = RenderList()
        Marked(Shape).Draw(Kind: 3, Model: matrix_identity_float4x4, Into: &List)
        #expect(List.SymbolSprites.count == 1)
        #expect(List.SymbolSprites.first?.Params.y == 3)
    }
}
