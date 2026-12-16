//
//  LabelTextures.swift
//  Match3-Metal
//
//  Created by Stuart Rankin on 12/14/26.
//

import CoreText
import Metal
import simd

/// The countdown numbers: white with a black outline, drawn once into a texture for each different text.
struct LabelTextures {
    /// The width of a label's square texture, and the world units per texel.
    static let Side = 256
    /// The size in the world of one texel of a label.
    static let WorldPerTexel: Float = 0.0065
    private static let FontSize: CGFloat = 96
    private static let OutlineSize: CGFloat = 24

    private var Cache: [String: MTLTexture] = [:]

    /// The texture for `Text`, drawn the first time it is asked for.
    ///
    /// - Parameters:
    ///   - Text: What the label says.
    ///   - Device: The GPU that holds the texture.
    mutating func Texture(_ Text: String, Device: MTLDevice) -> MTLTexture? {
        if let Found = Cache[Text] { return Found }
        let Made = Self.Make(Text, Device: Device)
        Cache[Text] = Made
        return Made
    }

    /// Draws `Text` into a new texture.
    ///
    /// - Parameters:
    ///   - Text: What the label says.
    ///   - Device: The GPU that holds the texture.
    private static func Make(_ Text: String, Device: MTLDevice) -> MTLTexture? {
        guard let Space = CGColorSpace(name: CGColorSpace.sRGB),
              let Context = CGContext(data: nil, width: Side, height: Side, bitsPerComponent: 8, bytesPerRow: Side * 4,
                                      space: Space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let Font = CTFontCreateUIFontForLanguage(.emphasizedSystem, FontSize, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, FontSize, nil)
        let Attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): Font,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]
        let Line = CTLineCreateWithAttributedString(NSAttributedString(string: Text, attributes: Attributes))
        let Bounds = CTLineGetBoundsWithOptions(Line, .useGlyphPathBounds)
        let Origin = CGPoint(x: CGFloat(Side) / 2 - Bounds.midX, y: CGFloat(Side) / 2 - Bounds.midY)
        Context.setLineJoin(.round)
        Context.setLineWidth(OutlineSize)
        Context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        Context.setTextDrawingMode(.stroke)
        Context.textPosition = Origin
        CTLineDraw(Line, Context)
        Context.setFillColor(CGColor(gray: 1, alpha: 1))
        Context.setTextDrawingMode(.fill)
        Context.textPosition = Origin
        CTLineDraw(Line, Context)

        let Description = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: Side, height: Side, mipmapped: false)
        guard let Pixels = Context.data, let Texture = Device.makeTexture(descriptor: Description) else { return nil }
        Texture.replace(region: MTLRegionMake2D(0, 0, Side, Side), mipmapLevel: 0, withBytes: Pixels, bytesPerRow: Side * 4)
        return Texture
    }
}
