//
//  LaunchOptions.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//  Ported from Godot via Claude.
//

import Foundation

/// Launch arguments for checking the game without a person at the keyboard, such as `--level=3`, `--cube` or `--capture=DIR`.
struct LaunchOptions {
    private let Arguments: [String]

    /// Reads options from `Arguments`; by default, those the app was launched with.
    ///
    /// - Parameter Arguments: The launch arguments to read.
    init(Arguments: [String] = ProcessInfo.processInfo.arguments) {
        self.Arguments = Arguments
    }

    /// Whether the switch `--Name` was passed.
    ///
    /// - Parameter Name: The switch's name, without the dashes.
    func Has(_ Name: String) -> Bool {
        Arguments.contains("--\(Name)")
    }

    /// The text of `--Name=value`, or nil if it was not passed.
    ///
    /// - Parameter Name: The option's name, without the dashes.
    func Value(_ Name: String) -> String? {
        let Prefix = "--\(Name)="
        return Arguments.first { $0.hasPrefix(Prefix) }.map { String($0.dropFirst(Prefix.count)) }
    }

    /// The value of `--Name=value` as a whole number, or nil.
    ///
    /// - Parameter Name: The option's name, without the dashes.
    func Number(_ Name: String) -> Int? {
        Value(Name).flatMap(Int.init)
    }
}
