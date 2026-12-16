//
//  PlatformView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import SwiftUI

#if os(macOS)
typealias PlatformView = NSView
#else
typealias PlatformView = UIView
#endif
