import Foundation

/// A visual check without a person at the keyboard. With `--capture=DIR` the game plays itself, saves pictures at set frames into
/// the folder and quits. `--lightning`, `--veil`, `--hint`, `--settings`, `--switch`, `--blast` and `--burst` change what happens.
struct CaptureScript {
    static let ShotFrames = [20, 35, 150, 330, 900]
    static let LastFrame = 905

    let Folder: String
    let Burst: Bool
    let Lightning: Bool
    let Veil: Bool
    let Hint: Bool
    let Settings: Bool
    let Switch: Bool
    /// `--blast`: the whole board is blown apart at frame 200, as at the end of a game.
    let Blast: Bool
    var Frame = 0

    init?(Options: LaunchOptions) {
        guard let Folder = Options.Value("capture") else { return nil }
        self.Folder = Folder
        try? FileManager.default.createDirectory(at: URL(filePath: Folder), withIntermediateDirectories: true)
        Burst = Options.Has("burst")
        Lightning = Options.Has("lightning")
        Veil = Options.Has("veil")
        Hint = Options.Has("hint")
        Settings = Options.Has("settings")
        Switch = Options.Has("switch")
        Blast = Options.Has("blast")
    }

    /// Whether to save a picture at this frame.
    var Saves: Bool {
        if Lightning { return Frame >= 31 && Frame <= 60 && Frame.isMultiple(of: 2) }
        if Hint { return Frame == 20 || Frame == 35 }
        if Self.ShotFrames.contains(Frame) { return true }
        if Blast && [203, 210, 220, 240].contains(Frame) { return true }
        if Veil && (Frame == 60 || Frame == 100) { return true }
        return Burst && Frame >= 120 && Frame <= 260 && Frame.isMultiple(of: 3)
    }

    var IsDone: Bool {
        if Lightning { return Frame > 62 }
        if Hint { return Frame > 40 }
        return Frame > Self.LastFrame
    }
}
