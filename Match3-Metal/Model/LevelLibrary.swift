//
//  LevelLibrary.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Foundation

/// The list of levels, read at run time from JSON files (see `LevelFormat.md`): `PrimaryLevelIndex.json` lists level files, and each
/// file holds a set of levels. Level N has the Nth place in the order the index lists the files.
///
/// The index is looked for in the user's `Levels` folder first (in Documents) and then among the files built into the app. A problem
/// in a file drops that level or file and is kept in `Problems`; the others still load.
final class LevelLibrary {
    /// The file listing the level files in order.
    static let IndexName = "PrimaryLevelIndex.json"
    /// The most a map can be, either way (cells), and the fewest cells a level can have open.
    static let MaxMapSize = 20
    /// The smallest width or height of a level map.
    static let MinMapSize = 3
    /// The fewest open cells a map may have.
    static let MinOpenCells = 3
    /// The most colors a level may use.
    static let MaxColors = 8
    /// The fewest colors a level may use.
    static let MinColors = 3
    /// Extra turns on top of the taps the goal needs, as a fraction of them.
    private static let FudgeMostPieces = 0.25
    private static let FudgeFewestPieces = 0.5
    private static let SecondsPerPiece = 1.0
    /// The goal pieces a turn is expected to clear.
    private static let PiecesPerTurn = 1.6
    private static let FewestBoardPieces = 9
    private static let MostBoardPieces = 195
    /// A difficulty ratio of `EasyRatio` or less is difficulty 1, `HardRatio` or more is 10.
    private static let EasyRatio = 0.3
    private static let HardRatio = 1.0

    /// The folder a player or author edits.
    let UserDirectory: URL
    /// The files built into the app: name -> URL.
    private let BuiltIn: [String: URL]
    /// Where the difficulty test's results are kept between launches.
    private let StatsURL: URL

    /// The levels that loaded.
    private(set) var Levels: [LevelDefinition] = []
    /// What was wrong with anything that did not load.
    private(set) var Problems: [String] = []
    /// A description of the folder the index was read from.
    private(set) var SourceName = ""
    private var UsesUserDirectory = false

    /// Loads the levels from the user's folder, or else the built-in files.
    ///
    /// - Parameters:
    ///   - UserDirectory: The folder of the user's own level files.
    ///   - BuiltIn: The level files shipped in the app.
    ///   - StatsURL: Where difficulty measurements are saved.
    init(UserDirectory: URL = URL.documentsDirectory.appending(path: "Levels"),
         BuiltIn: [String: URL] = LevelLibrary.BundledFiles(),
         StatsURL: URL = URL.applicationSupportDirectory.appending(path: "LevelDifficulty.json")) {
        self.UserDirectory = UserDirectory
        self.BuiltIn = BuiltIn
        self.StatsURL = StatsURL
        Reload()
    }

    /// The level files shipped in the app, by file name.
    static func BundledFiles() -> [String: URL] {
        let Files = Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        return Dictionary(Files.map { ($0.lastPathComponent, $0) }, uniquingKeysWith: { First, _ in First })
    }

    /// How many levels there are.
    var Count: Int { Levels.count }

    /// Reads the index and every level file again.
    func Reload() {
        Levels = []
        Problems = []
        UsesUserDirectory = FileManager.default.fileExists(atPath: UserDirectory.appending(path: Self.IndexName).path())
        SourceName = UsesUserDirectory ? UserDirectory.path(percentEncoded: false) : "the app"
        guard let Index = ReadJSON(Self.IndexName) as? [String: Any], let Files = Index["Files"] as? [Any] else {
            Problem("\(Self.IndexName): needs an object with a \"Files\" list")
            return
        }
        for Entry in Files {
            if let Name = Entry as? String {
                LoadFile(Name)
            } else if let Name = (Entry as? [String: Any])?["File"] as? String {
                LoadFile(Name)
            } else {
                Problem("\(Self.IndexName): a \"Files\" entry must be a file name or {\"File\": name}")
            }
        }
        LoadStats()
    }

    /// Copies the built-in level files into the user's folder (those not already there). Returns that folder's path.
    func ExportBuiltIn() -> String {
        let Manager = FileManager.default
        do {
            try Manager.createDirectory(at: UserDirectory, withIntermediateDirectories: true)
            for (Name, Source) in BuiltIn {
                let Target = UserDirectory.appending(path: Name)
                if !Manager.fileExists(atPath: Target.path(percentEncoded: false)) {
                    try Manager.copyItem(at: Source, to: Target)
                }
            }
        } catch {
            Problem("Copying level files: \(error.localizedDescription)")
        }
        return UserDirectory.path(percentEncoded: false)
    }

    /// Records and prints a problem.
    ///
    /// - Parameter Text: What went wrong.
    private func Problem(_ Text: String) {
        Problems.append(Text)
        print("Levels: \(Text)")
    }

    /// The parsed contents of a level file, or nil with a problem recorded.
    ///
    /// - Parameter Name: The file's name.
    private func ReadJSON(_ Name: String) -> Any? {
        let Location = UsesUserDirectory ? UserDirectory.appending(path: Name) : BuiltIn[Name]
        guard let Location, let Contents = try? Data(contentsOf: Location) else {
            Problem("\(Name): no such file")
            return nil
        }
        do {
            return try JSONSerialization.jsonObject(with: Contents)
        } catch {
            Problem("\(Name): \(error.localizedDescription)")
            return nil
        }
    }

    /// Loads the levels in one file.
    ///
    /// - Parameter FileName: The file's name.
    private func LoadFile(_ FileName: String) {
        let Contents = ReadJSON(FileName)
        guard let Object = Contents as? [String: Any], let Entries = Object["Levels"] as? [Any] else {
            if Contents != nil { Problem("\(FileName): needs an object with a \"Levels\" list") }
            return
        }
        for (Offset, Entry) in Entries.enumerated() {
            let Place = "\(FileName), level \(Offset + 1)"
            guard let Fields = Entry as? [String: Any] else {
                Problem("\(Place): a level must be an object")
                continue
            }
            guard let Level = Parse(Fields, FileName: FileName, Position: Offset + 1, Number: Levels.count + 1, Place: Place) else { continue }
            if Levels.contains(where: { $0.Id == Level.Id }) {
                Problem("\(Place): the Id \"\(Level.Id)\" is already used by another level")
                continue
            }
            Levels.append(Level)
        }
    }

    /// `Value` as a whole number, if it is a number.
    ///
    /// - Parameter Value: A value read from JSON.
    private static func Integer(_ Value: Any?) -> Int? {
        (Value as? NSNumber)?.intValue
    }

    /// What a file's level entry says as a `LevelDefinition`, or nil (with the problems noted) if it cannot be played.
    ///
    /// - Parameters:
    ///   - Fields: The level's JSON entry.
    ///   - FileName: The file it is in.
    ///   - Position: Its position in the file.
    ///   - Number: Its number among all levels.
    ///   - Place: How to describe it in problem messages.
    func Parse(_ Fields: [String: Any], FileName: String, Position: Int, Number: Int, Place: String) -> LevelDefinition? {
        let Level = LevelDefinition()
        Level.Source = FileName
        let Stem = (FileName as NSString).deletingPathExtension
        Level.Id = Fields["Id"] as? String ?? "\(Stem) \(Position)"
        Level.Name = Fields["Name"] as? String ?? "Level \(Number)"
        Level.Difficulty = Self.Integer(Fields["Difficulty"]) ?? Self.InitialDifficulty(Number)
        let Colors = Self.Integer(Fields["Colors"]) ?? 0
        if Colors < Self.MinColors || Colors > Self.MaxColors {
            Problem("\(Place): \"Colors\" must be \(Self.MinColors) to \(Self.MaxColors)")
            return nil
        }
        Level.ColorCount = Colors
        if !ParseMap(Fields, Level, Place) { return nil }
        var Total = 0
        guard let Goals = Fields["Goals"] as? [Any], !Goals.isEmpty else {
            Problem("\(Place): needs a \"Goals\" list of {\"Group\": n, \"Remove\": pieces}")
            return nil
        }
        for Goal in Goals {
            let Entry = Goal as? [String: Any]
            let Group = Self.Integer(Entry?["Group"]) ?? -1
            let Pieces = Self.Integer(Entry?["Remove"]) ?? 0
            if Group < 0 || Group >= Colors || Pieces <= 0 {
                Problem("\(Place): a goal needs a \"Group\" from 0 to \(Colors - 1) and a \"Remove\" above 0")
                return nil
            }
            Level.ColorGoals.append(ColorGoal(Kind: Group, Count: Pieces))
            Total += Pieces
        }
        let BoardPieces = Level.Dimensions.x * Level.Dimensions.y - Level.PresetGaps.count - Level.PresetBlockers.count
        Level.TurnCount = Self.Integer(Fields["Turns"]) ?? Self.TurnsFor(Pieces: Total, BoardPieces: BoardPieces)
        Level.TimeCount = (Fields["Time"] as? NSNumber)?.doubleValue ?? Double(Total) * Self.SecondsPerPiece
        if Level.TurnCount <= 0 || Level.TimeCount <= 0 {
            Problem("\(Place): \"Turns\" and \"Time\" must be above 0")
            return nil
        }
        if let Value = Fields["Shape"] {
            Level.Shape = Self.Find(BlockShape.allCases, Value, Name: \.Name)
            if Level.Shape == nil {
                Problem("\(Place): unknown \"Shape\" \(Value) (use one of \(BlockShape.allCases.map(\.Name).joined(separator: ", ")))")
                return nil
            }
        }
        if let Value = Fields["RemovalEffect"] {
            Level.Effect = Self.Find(RemovalEffect.allCases, Value, Name: \.Name)
            if Level.Effect == nil {
                Problem("\(Place): unknown \"RemovalEffect\" \(Value) (use one of \(RemovalEffect.allCases.map(\.Name).joined(separator: ", ")))")
                return nil
            }
        }
        if let Value = Fields["AutoRotate"] {
            guard let Turns = Value as? Bool else {
                Problem("\(Place): \"AutoRotate\" must be true or false")
                return nil
            }
            Level.AutoRotate = Turns
        }
        return Level
    }

    /// A choice given by name (any case) or index.
    ///
    /// - Parameters:
    ///   - Choices: The choices to search.
    ///   - Value: A value read from JSON.
    ///   - Name: The part of a choice that holds its name.
    private static func Find<Choice>(_ Choices: [Choice], _ Value: Any, Name: KeyPath<Choice, String>) -> Choice? {
        if let Text = Value as? String {
            return Choices.first { $0[keyPath: Name].lowercased() == Text.lowercased() }
        }
        if let Index = Integer(Value), Choices.indices.contains(Index) {
            return Choices[Index]
        }
        return nil
    }

    private struct Meaning {
        enum MeaningType: String { case Gap, Blocker, Piece }
        /// What the map symbol stands for.
        let Is: MeaningType
        /// The color group of a preset piece, or -1.
        var Group = -1
        /// The countdown of a preset piece.
        var Count = 0
    }

    /// Reads "Map" and "Legend" into the level's size, gaps, Blockers and fixed pieces.
    ///
    /// - Parameters:
    ///   - Fields: The level's JSON entry.
    ///   - Level: The level being filled in.
    ///   - Place: How to describe it in problem messages.
    private func ParseMap(_ Fields: [String: Any], _ Level: LevelDefinition, _ Place: String) -> Bool {
        guard let Map = Fields["Map"] as? [Any], !Map.isEmpty else {
            Problem("\(Place): needs a \"Map\": a list of text rows")
            return false
        }
        guard let Rows = Map as? [String] else {
            Problem("\(Place): every row of the \"Map\" must be text")
            return false
        }
        let Width = Rows.map(\.count).max() ?? 0
        let Height = Rows.count
        let Range = Self.MinMapSize...Self.MaxMapSize
        if !Range.contains(Width) || !Range.contains(Height) {
            Problem("\(Place): the map must be \(Self.MinMapSize) to \(Self.MaxMapSize) cells each way (it is \(Width) x \(Height))")
            return false
        }
        guard let Legend = Legends(Fields["Legend"], Level.ColorCount, Place) else { return false }
        Level.Dimensions = SIMD3(Width, Height, 0)
        for (Row, Text) in Rows.enumerated() {
            let Line = Array(Text)
            for Col in 0..<Width {
                // A short row is finished with gaps.
                let Symbol: Character = Col < Line.count ? Line[Col] : "."
                guard let Found = Legend[Symbol] else {
                    Problem("\(Place): the map has \"\(Symbol)\" (row \(Row + 1), column \(Col + 1)), which is not in the Legend")
                    return false
                }
                let Cell = GridCell(Col, Row)
                switch Found.Is {
                case .Gap:
                    Level.PresetGaps.append(Cell)
                case .Blocker:
                    Level.PresetBlockers.append(Cell)
                case .Piece:
                    if Found.Group >= 0 {
                        Level.PresetPieces.append(BoardModel.Preset(Cell: Cell, Kind: Found.Group, Count: Found.Count))
                    } else if Found.Count > 0 {
                        // A random color with a countdown: the color is picked now, so the level is the same every time.
                        Level.PresetPieces.append(BoardModel.Preset(Cell: Cell, Kind: (Col * 7 + Row * 3) % Level.ColorCount, Count: Found.Count))
                    }
                }
            }
        }
        if !ParseFlow(Fields, Level, Place) { return false }
        let Check = BoardModel(Width: Width, Height: Height, ColorCount: Level.ColorCount, Seed: 1,
                               PresetBlockers: Level.PresetBlockers, PresetGaps: Level.PresetGaps, Flow: Level.Flow)
        let Open = Width * Height - Level.PresetGaps.count - Level.PresetBlockers.count
        if Open < Self.MinOpenCells || Check.LargestRegion < BoardModel.MinimumGroupSize {
            let Size = BoardModel.MinimumGroupSize
            Problem("\(Place): no group of \(Size) can ever form: at least \(Size) open cells must touch")
            return false
        }
        if let Cell = Level.Flow?.Loop(Check) {
            Problem("\(Place): the flow loops back on itself at column \(Cell.x), row \(Cell.y)")
            return false
        }
        return true
    }

    /// Reads the optional "Flow" and "Links". The flow is all or nothing: unless every open cell has a direction or a link, it is
    /// ignored (with a note in `Problems`).
    ///
    /// - Parameters:
    ///   - Fields: The level's JSON entry.
    ///   - Level: The level being filled in.
    ///   - Place: How to describe it in problem messages.
    private func ParseFlow(_ Fields: [String: Any], _ Level: LevelDefinition, _ Place: String) -> Bool {
        if Fields["Flow"] == nil && Fields["Links"] == nil { return true }
        let Width = Level.Dimensions.x
        let Height = Level.Dimensions.y
        let Field = FlowField(Width: Width, Height: Height)
        if let Value = Fields["Flow"] {
            guard let Rows = Value as? [Any], Rows.count <= Height else {
                Problem("\(Place): \"Flow\" must be a list of text rows, no more than the map has")
                return false
            }
            for (Row, Entry) in Rows.enumerated() {
                guard let Line = Entry as? String, Line.count <= Width else {
                    Problem("\(Place): \"Flow\" row \(Row + 1) must be text no longer than the map's rows")
                    return false
                }
                for (Col, Symbol) in Line.enumerated() {
                    if let Direction = FlowField.Symbols[Symbol] {
                        Field.Dirs[Col][Row] = Direction
                    } else if ![".", "-", " "].contains(Symbol) {
                        Problem("\(Place): \"Flow\" has \"\(Symbol)\" (row \(Row + 1), column \(Col + 1)); use v ^ < > or .")
                        return false
                    }
                }
            }
        }
        if let Value = Fields["Links"] {
            guard let Links = Value as? [Any] else {
                Problem("\(Place): \"Links\" must be a list of {\"From\": [col, row], \"To\": [col, row]}")
                return false
            }
            let Blocked = Set(Level.PresetGaps + Level.PresetBlockers)
            for Link in Links {
                let Entry = Link as? [String: Any]
                let From = Self.CellOf(Entry?["From"])
                let To = Self.CellOf(Entry?["To"])
                let Fits = { (Cell: GridCell) in Cell.x >= 0 && Cell.y >= 0 && Cell.x < Width && Cell.y < Height }
                guard let From, let To, Fits(From), Fits(To), From != To, !Blocked.contains(From), !Blocked.contains(To),
                      Field.Links[From] == nil else {
                    Problem("\(Place): a link needs a \"From\" and a different \"To\", each [col, row] on an open cell of the map, and one link per cell")
                    return false
                }
                Field.Links[From] = To
            }
        }
        let Open = BoardModel(Width: Width, Height: Height, ColorCount: Level.ColorCount, Seed: 1,
                              PresetBlockers: Level.PresetBlockers, PresetGaps: Level.PresetGaps)
        if !Field.CoversEveryCell(Open) {
            Problem("\(Place): note: not every open cell has a Flow direction or a Link, so the whole Flow is ignored and gravity applies")
            return true
        }
        Level.Flow = Field
        return true
    }

    /// A cell from a two-number list.
    ///
    /// - Parameter Value: A value read from JSON.
    private static func CellOf(_ Value: Any?) -> GridCell? {
        guard let Pair = Value as? [NSNumber], Pair.count == 2 else { return nil }
        return GridCell(Pair[0].intValue, Pair[1].intValue)
    }

    /// The map symbols and what they mean, or nil (with the problem noted) if a Legend entry is wrong.
    ///
    /// - Parameters:
    ///   - Given: The level's own map symbols, as read from JSON.
    ///   - Colors: How many colors the level uses.
    ///   - Place: How to describe the level in problem messages.
    private func Legends(_ Given: Any?, _ Colors: Int, _ Place: String) -> [Character: Meaning]? {
        var Result: [Character: Meaning] = [".": Meaning(Is: .Gap), "#": Meaning(Is: .Piece), "B": Meaning(Is: .Blocker)]
        guard let Given else { return Result }
        guard let Entries = Given as? [String: Any] else {
            Problem("\(Place): \"Legend\" must be an object")
            return nil
        }
        for (Key, Value) in Entries {
            guard Key.count == 1, let Symbol = Key.first, let Entry = Value as? [String: Any] else {
                Problem("\(Place): a Legend key is one character, and its value an object")
                return nil
            }
            let Implied = Entry["Group"] != nil || Entry["Count"] != nil ? "Piece" : ""
            guard let Kind = Meaning.MeaningType(rawValue: Entry["Type"] as? String ?? Implied) else {
                Problem("\(Place): Legend \"\(Key)\" needs a \"Type\" of Gap, Blocker or Piece")
                return nil
            }
            let Group = Self.Integer(Entry["Group"]) ?? -1
            let Count = Self.Integer(Entry["Count"]) ?? 0
            if Group >= Colors || Count < 0 {
                Problem("\(Place): Legend \"\(Key)\": \"Group\" must be below \(Colors) and \"Count\" 0 or more")
                return nil
            }
            if Kind == .Blocker && (Entry["Count"] != nil || Entry["Group"] != nil) {
                Problem("\(Place): Legend \"\(Key)\": a Blocker has no Group and its count cannot go down, so it takes no \"Count\"")
                return nil
            }
            Result[Symbol] = Meaning(Is: Kind, Group: Group, Count: Count)
        }
        return Result
    }

    /// The difficulty a level has before the difficulty test has measured it: its number in the list, up to 10.
    ///
    /// - Parameter Number: The level's number.
    static func InitialDifficulty(_ Number: Int) -> Int {
        min(max(Number, LevelDefinition.MinDifficulty), LevelDefinition.MaxDifficulty)
    }

    /// The difficulty, 1 to 10, of a level needing `MeanTurns` of the turns allowed.
    ///
    /// - Parameters:
    ///   - MeanTurns: The average turns needed to finish.
    ///   - AllowedTurns: The turns the level allows.
    static func DifficultyFor(MeanTurns: Double, AllowedTurns: Int) -> Int {
        let Ratio = MeanTurns / max(Double(AllowedTurns), 1)
        return min(max(Int((1 + 9 * (Ratio - EasyRatio) / (HardRatio - EasyRatio)).rounded()), 1), 10)
    }

    /// Turns for a goal of `Pieces` pieces on a board with this many pieces.
    ///
    /// - Parameters:
    ///   - Pieces: The pieces to be removed.
    ///   - BoardPieces: The open cells on the board.
    static func TurnsFor(Pieces: Int, BoardPieces: Int) -> Int {
        let Fraction = min(max(Double(BoardPieces - FewestBoardPieces) / Double(MostBoardPieces - FewestBoardPieces), 0), 1)
        let Base = Int((Double(Pieces) / PiecesPerTurn).rounded(.up))
        let Fudge = FudgeFewestPieces + (FudgeMostPieces - FudgeFewestPieces) * Fraction
        return Base + Int((Double(Base) * Fudge).rounded(.up))
    }

    // MARK: Difficulty test results

    private struct Stats: Codable {
        /// The average number of turns the bot needed.
        var MeanTurns: Double
        /// The share of the bot's games won.
        var WinRate: Double
        /// The turns allowed when these were measured.
        var Turns: Int
    }

    /// The saved difficulty measurements.
    private func ReadStats() -> [String: Stats] {
        guard let Contents = try? Data(contentsOf: StatsURL) else { return [:] }
        return (try? JSONDecoder().decode([String: Stats].self, from: Contents)) ?? [:]
    }

    /// Records a level's test result and saves it for the next launch.
    ///
    /// - Parameters:
    ///   - Index: The level's index.
    ///   - MeanTurns: The average turns the bot needed.
    ///   - WinRate: The share of games the bot won.
    func Record(Index: Int, MeanTurns: Double, WinRate: Double) {
        let Level = Levels[Index]
        Level.MeanTurns = MeanTurns
        Level.WinRate = WinRate
        Level.Difficulty = Self.DifficultyFor(MeanTurns: MeanTurns, AllowedTurns: Level.TurnCount)
        var All = ReadStats()
        All[Level.Id] = Stats(MeanTurns: MeanTurns, WinRate: WinRate, Turns: Level.TurnCount)
        do {
            try FileManager.default.createDirectory(at: StatsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(All).write(to: StatsURL)
        } catch {
            Problem("Saving the difficulty results: \(error.localizedDescription)")
        }
    }

    /// Puts the saved test results back into the levels. A result measured for a different number of turns is ignored.
    private func LoadStats() {
        let All = ReadStats()
        for Level in Levels {
            guard let Saved = All[Level.Id], Saved.Turns == Level.TurnCount else { continue }
            Level.MeanTurns = Saved.MeanTurns
            Level.WinRate = Saved.WinRate
            Level.Difficulty = Self.DifficultyFor(MeanTurns: Saved.MeanTurns, AllowedTurns: Level.TurnCount)
        }
    }
}
