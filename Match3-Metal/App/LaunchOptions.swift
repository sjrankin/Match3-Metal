import Foundation

/// Launch arguments for checking the game without a person at the keyboard, such as `--level=3`, `--cube` or `--capture=DIR`.
struct LaunchOptions {
    private let Arguments: [String]

    init(Arguments: [String] = ProcessInfo.processInfo.arguments) {
        self.Arguments = Arguments
    }

    func Has(_ Name: String) -> Bool {
        Arguments.contains("--\(Name)")
    }

    func Value(_ Name: String) -> String? {
        let Prefix = "--\(Name)="
        return Arguments.first { $0.hasPrefix(Prefix) }.map { String($0.dropFirst(Prefix.count)) }
    }

    func Number(_ Name: String) -> Int? {
        Value(Name).flatMap(Int.init)
    }
}
