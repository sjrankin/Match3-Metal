//
//  GameController+Capture.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Screenshots, and the scripted run of `--capture`.
extension GameController {
    /// Applies the launch options that change how the first game looks. Called once the window is drawing.
    func ApplyLookOptions() {
        if let Number = Options.Number("shape"), let Look = BlockShape(rawValue: Number) { Shape = Look }
        if let Number = Options.Number("background"), let Kind = BackgroundKind(rawValue: Number) { Background = Kind }
        if let Number = Options.Number("effect"), let Kind = RemovalEffect(rawValue: Number) { Effect = Kind }
        if Options.Has("explode") { Effect = .Explode }
        if Options.Has("minime") { Effect = .MiniMe }
        if let Number = Options.Number("gameover"), let Kind = GameOverEffect(rawValue: Number) { EndEffect = Kind }
        if let Degrees = Options.Value("yaw").flatMap(Float.init) { Board.Yaw = Degrees * .pi / 180 }
        if let Degrees = Options.Value("tilt").flatMap(Float.init) { Board.Tilt = Degrees * .pi / 180 }
        if Options.Has("metallic") { Metallic = true }
        if Options.Has("specular") { Specular = true }
        if Options.Has("rotate") { AutoRotate = true }
        for Index in Options.Value("malicious")?.split(separator: ",").compactMap({ Int($0) }) ?? [] {
            if let Switch = MaliciousSwitch(rawValue: Index) { SetMalicious(Switch, true) }
        }
        if Options.Has("settings") && Capture == nil { SettingsOpen = true }
    }

    /// One frame of the scripted run. Returns the file a picture of this frame should go to, if any.
    func CaptureStep() -> URL? {
        guard var Script = Capture else { return nil }
        Script.Frame += 1
        Capture = Script
        let Frame = Script.Frame
        if Script.Switch && Frame == 200 { SwitchBoardType(To: Is3D ? .Flat : .Cube) }
        if Script.Blast && Frame == 200 { Board.ExplodeAll() }
        if Script.Lightning {
            if Frame == 2 { Attract = false }
            if Frame == 30 { Board.AttractStep() }
        } else if Script.Hint {
            if Frame == 2 { Attract = false }
            if Frame == 25 { Board2D.ShowHint() }
        } else {
            if Frame == 2 { Attract = false }
            if Frame == 8 && !Script.Veil { Shuffle() }
            if Frame == 25 && Script.Veil { Board.VeilOn(0) }
            if Frame == 25 && Script.Settings { SettingsOpen = true }
            if Frame == 120 && !Script.Veil { Attract = true }
        }
        if Script.IsDone {
            exit(0)
        }
        guard Script.Saves else { return nil }
        return URL(filePath: Script.Folder).appending(path: "Shot\(Frame.formatted(.number.precision(.integerLength(4)).grouping(.never))).png")
    }

    /// Where the screenshot button saves: the Pictures folder, named with the date and time.
    func ScreenshotURL() -> URL {
        let Stamp = Date.now.formatted(.verbatim(
            "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))-\(minute: .twoDigits)-\(second: .twoDigits)",
            timeZone: .current, calendar: .current))
        return URL.picturesDirectory.appending(path: "Match3 \(Stamp).png")
    }
}

extension CGImage {
    /// Writes the image as a PNG, saying whether it worked.
    ///
    /// - Parameter File: Where to save the picture.
    @discardableResult
    func WritePNG(To File: URL) -> Bool {
        guard let Destination = CGImageDestinationCreateWithURL(File as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(Destination, self, nil)
        return CGImageDestinationFinalize(Destination)
    }
}
