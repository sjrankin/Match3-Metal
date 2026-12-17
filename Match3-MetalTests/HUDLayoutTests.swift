//
//  HUDLayoutTests.swift
//  Match3-MetalTests
//
//  Created by Stuart Rankin on 12/16/26.
//

import CoreGraphics
import Testing
@testable import Match3_Metal

struct HUDLayoutTests {
    /// The board, centered and as large as its share, never reaches the Play button.
    ///
    /// - Parameters:
    ///   - Screen: The screen's size.
    ///   - Play: Where the Play button goes on that screen.
    @Test(arguments: [
        (CGSize(width: 390, height: 844), CGRect(x: 135, y: 726, width: 120, height: 66)),
        (CGSize(width: 956, height: 440), CGRect(x: 78, y: 337, width: 120, height: 66)),
        (CGSize(width: 667, height: 375), CGRect(x: 16, y: 293, width: 120, height: 66)),
        (CGSize(width: 1194, height: 834), CGRect(x: 16, y: 732, width: 130, height: 66)),
        (CGSize(width: 834, height: 1194), CGRect(x: 357, y: 1092, width: 120, height: 66)),
        (CGSize(width: 1133, height: 744), CGRect(x: 16, y: 642, width: 130, height: 66)),
        (CGSize(width: 744, height: 1133), CGRect(x: 312, y: 1031, width: 120, height: 66)),
        (CGSize(width: 1366, height: 1024), CGRect(x: 16, y: 922, width: 130, height: 66)),
        (CGSize(width: 1024, height: 1366), CGRect(x: 452, y: 1264, width: 120, height: 66)),
        (CGSize(width: 320, height: 1024), CGRect(x: 100, y: 922, width: 120, height: 66))
    ])
    func TheBoardStaysClearOfThePlayButton(Screen: CGSize, Play: CGRect) throws {
        var Layout = HUDLayout()
        Layout.Screen = Screen
        Layout.PlayButton = Play
        let Share = try #require(Layout.BoardShares.first)
        let Width = Screen.width * CGFloat(Share.Width)
        let Height = Screen.height * CGFloat(Share.Height)
        let Board = CGRect(x: (Screen.width - Width) / 2, y: (Screen.height - Height) / 2, width: Width, height: Height)
        #expect(!Board.intersects(Play))
    }

    /// Under or beside the clock and badges, the board never reaches them.
    ///
    /// - Parameter Screen: A portrait screen's size.
    @Test(arguments: [CGSize(width: 390, height: 844), CGSize(width: 834, height: 1194), CGSize(width: 1024, height: 1366)])
    func TheBoardStaysClearOfTheReadouts(Screen: CGSize) {
        var Layout = HUDLayout()
        Layout.Screen = Screen
        Layout.PlayButton = CGRect(x: Screen.width / 2 - 60, y: Screen.height - 118, width: 120, height: 66)
        Layout.Readouts = CGRect(x: 16, y: 63, width: 90, height: 190)
        for Share in Layout.BoardShares {
            let Width = Screen.width * CGFloat(Share.Width)
            let Height = Screen.height * CGFloat(Share.Height)
            let Board = CGRect(x: (Screen.width - Width) / 2, y: (Screen.height - Height) / 2, width: Width, height: Height)
            #expect(!Board.intersects(Layout.Readouts))
            #expect(!Board.intersects(Layout.PlayButton))
        }
    }
}
