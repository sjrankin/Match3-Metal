//
//  BoardLayout.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

/// The shapes of the irregular 2D boards. A layout is a picture of the board, one string per row, top row first: `#` is a cell,
/// `.` is a gap. The cells of a layout are all connected along their sides.
struct BoardLayout {
    /// The layout's name.
    let Name: String
    /// One string for each row, marking which cells are part of the board.
    let Rows: [String]

    /// Columns x rows of the layout's rectangle.
    var Size: GridCell { GridCell(Rows[0].count, Rows.count) }

    /// The gap cells of the layout.
    var Gaps: [GridCell] {
        var Result: [GridCell] = []
        for (Row, Line) in Rows.enumerated() {
            for (Col, Symbol) in Line.enumerated() where Symbol != "#" {
                Result.append(GridCell(Col, Row))
            }
        }
        return Result
    }

    /// How many cells (pieces and Blockers) the layout has.
    var CellCount: Int { Size.x * Size.y - Gaps.count }

    /// The name of the plain rectangle.
    static let RectangleName = "Rectangle"

    /// "Rectangle" first, then every layout. A saved choice is an index into this list.
    static var Names: [String] { [RectangleName] + All.map(\.Name) }

    /// The layout called `Name`, if there is one.
    ///
    /// - Parameter Name: The layout's name.
    static func Named(_ Name: String) -> BoardLayout? {
        All.first { $0.Name == Name }
    }

    /// Every irregular layout.
    static let All: [BoardLayout] = [
        BoardLayout(Name: "Diamond", Rows: [
            "....#....", "...###...", "..#####..", ".#######.", "#########", ".#######.", "..#####..", "...###...", "....#....",
        ]),
        BoardLayout(Name: "Cross", Rows: [
            "...###...", "...###...", "...###...", "#########", "#########", "#########", "...###...", "...###...", "...###...",
        ]),
        BoardLayout(Name: "Hourglass", Rows: [
            "#########", ".#######.", "..#####..", "...###...", "...###...", "...###...", "..#####..", ".#######.", "#########",
        ]),
        BoardLayout(Name: "Heart", Rows: [
            ".###.###.", "#########", "#########", "#########", ".#######.", "..#####..", "...###...", "....#....",
        ]),
        BoardLayout(Name: "Ring", Rows: [
            "#########", "#########", "#########", "###...###", "###...###", "###...###", "#########", "#########", "#########",
        ]),
        BoardLayout(Name: "Octagon", Rows: [
            "..####..", ".######.", "########", "########", "########", "########", ".######.", "..####..",
        ]),
    ]
}
