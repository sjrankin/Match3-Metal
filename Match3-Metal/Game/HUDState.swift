/// What the controls over the board show right now.
struct HUDState: Equatable {
    var ClockTitle = ""
    var ClockText = ""
    var Status = ""
    var LevelName = ""
    var Goals: [GoalStatus] = []
    var ShowReadouts = false
    var ShowPlay = false
    var ShowNext = false
    var Fps = 0
}
