//
//  MetalLayerView.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import QuartzCore
import SwiftUI

/// The platform view holding the Metal layer. A display link steps the game and draws it once per frame.
final class MetalLayerView: PlatformView {
    /// The game to step and draw.
    var Controller: GameController?
    private let Renderer3D = Renderer()
    private var Link: CADisplayLink?
    private var AppliedFrameRate = -1
    /// A small window is drawn larger than it is and scaled down, to keep edges smooth.
    private static let TargetRenderHeight: CGFloat = 2400
    private static let MaxSuperSampling: CGFloat = 2

    #if os(macOS)
    /// A Metal-backed view for macOS.
    ///
    /// - Parameter frame: The view's frame.
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        Configure()
    }

    /// Makes the view's layer a Metal layer.
    override func makeBackingLayer() -> CALayer {
        CAMetalLayer()
    }

    /// Starts or stops drawing as the view enters or leaves a window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        Restart()
    }

    /// Zooms with the scroll wheel.
    ///
    /// - Parameter Event: The scroll event.
    override func scrollWheel(with Event: NSEvent) {
        let Delta = Event.scrollingDeltaY
        if Delta == 0 { return }
        Controller?.Zoom(Steps: Event.hasPreciseScrollingDeltas ? Float(Delta / 20) : (Delta > 0 ? 1 : -1))
    }
    #else
    /// Makes the view's layer a Metal layer.
    override class var layerClass: AnyClass { CAMetalLayer.self }

    /// A Metal-backed view for iOS.
    ///
    /// - Parameter frame: The view's frame.
    override init(frame: CGRect) {
        super.init(frame: frame)
        Configure()
    }

    /// Starts or stops drawing as the view enters or leaves a window.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        Restart()
    }
    #endif

    /// Not supported: the view is only made in code.
    ///
    /// - Parameter coder: The archive to read from.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private var MetalLayer: CAMetalLayer? { layer as? CAMetalLayer }

    /// Sets up the Metal layer.
    private func Configure() {
        guard let MetalLayer else { return }
        MetalLayer.device = Renderer3D?.Device
        MetalLayer.pixelFormat = PipelineSet.OutputFormat
        MetalLayer.framebufferOnly = false
        MetalLayer.isOpaque = true
    }

    /// The display link runs only while the view is in a window (it retains its target).
    private func Restart() {
        Link?.invalidate()
        Link = nil
        guard window != nil else { return }
        #if os(macOS)
        let New = displayLink(target: self, selector: #selector(Frame(_:)))
        #else
        let New = CADisplayLink(target: self, selector: #selector(Frame(_:)))
        #endif
        AppliedFrameRate = -1
        New.add(to: .main, forMode: .common)
        Link = New
        Controller?.ApplyLookOptions()
    }

    /// Tells the display link the frame rate limit when it changes.
    ///
    /// - Parameters:
    ///   - Limit: The most frames a second, or 0 for no limit.
    ///   - Link: The display link to set.
    private func ApplyFrameRate(_ Limit: Int, _ Link: CADisplayLink) {
        guard Limit != AppliedFrameRate else { return }
        AppliedFrameRate = Limit
        if Limit == 0 {
            Link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
        } else {
            let Rate = Float(Limit)
            Link.preferredFrameRateRange = CAFrameRateRange(minimum: min(Rate, 30), maximum: Rate, preferred: Rate)
        }
    }

    private var DrawableSize: CGSize {
        #if os(macOS)
        let Pixels = convertToBacking(bounds).size
        let Sampling = min(max(Self.TargetRenderHeight / max(Pixels.height, 1), 1), Self.MaxSuperSampling)
        return CGSize(width: (Pixels.width * Sampling).rounded(), height: (Pixels.height * Sampling).rounded())
        #else
        let Scale = traitCollection.displayScale
        return CGSize(width: (bounds.width * Scale).rounded(), height: (bounds.height * Scale).rounded())
        #endif
    }

    /// Steps the game and draws it, once per frame.
    ///
    /// - Parameter Link: The display link that fired.
    @objc private func Frame(_ Link: CADisplayLink) {
        guard let Controller, let MetalLayer, let Renderer3D else { return }
        ApplyFrameRate(Controller.FrameRate, Link)
        let Size = DrawableSize
        if Size.width < 1 || Size.height < 1 { return }
        Controller.ViewResized(bounds.size)
        if MetalLayer.drawableSize != Size { MetalLayer.drawableSize = Size }
        let File = Controller.CaptureStep()
        let List = Controller.Step(Link.timestamp)
        if let File {
            Renderer3D.Capture = { Image in
                Image.WritePNG(To: File)
            }
        } else if Controller.ScreenshotWanted {
            Controller.ScreenshotWanted = false
            let Target = Controller.ScreenshotURL()
            Renderer3D.Capture = { Image in
                let Saved = Image.WritePNG(To: Target)
                print(Saved ? "Screenshot saved to \(Target.path(percentEncoded: false))" : "Screenshot failed")
            }
        }
        Renderer3D.Draw(List, Scene: Controller.Scene, Into: MetalLayer)
    }
}
