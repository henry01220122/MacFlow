import AppKit

for n in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let size = n * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = AffineTransform(scale: CGFloat(size) / 1024)
    (t as NSAffineTransform).concat()
    func tile(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath
    {
      NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
    }
    NSGradient(
      starting: NSColor(srgbRed: 0.07, green: 0.11, blue: 0.36, alpha: 1),
      ending: NSColor(srgbRed: 0.11, green: 0.56, blue: 0.9, alpha: 1))!.draw(
        in: tile(84, 84, 856, 856, 192), angle: 62)
    NSColor.white.setFill()
    tile(220, 251, 236, 522, 57).fill()
    NSColor(srgbRed: 0.32, green: 1, blue: 0.86, alpha: 1).setFill()
    tile(504, 511, 300, 262, 55).fill()
    NSColor.white.withAlphaComponent(0.72).setFill()
    tile(504, 251, 210, 212, 55).fill()
    let suffix = scale == 1 ? "" : "@2x"
    try rep.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: "build/Flow.iconset/icon_\(n)x\(n)\(suffix).png"))
  }
}
