import SwiftUI

#if os(macOS)
typealias PlatformView = NSView
#else
typealias PlatformView = UIView
#endif
