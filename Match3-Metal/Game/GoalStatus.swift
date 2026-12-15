/// One color of the goal and how many pieces of it are still to remove.
struct GoalStatus: Equatable, Identifiable {
    let Kind: Int
    let Remaining: Int

    var id: Int { Kind }
}
