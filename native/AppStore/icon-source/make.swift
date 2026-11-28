import AppKit
import CoreGraphics
// Crop the tile out of the picture (tile edges measured: x 66…1186, y 61…1156) and make a full-bleed square, no alpha.
let src = NSImage(contentsOfFile: "src.png")!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
let crop = src.cropping(to: CGRect(x: 74, y: 66, width: 1104, height: 1084))!
func render(_ size: Int, scale: CGFloat, out: String) {
  let cs = CGColorSpace(name: CGColorSpace.sRGB)!
  let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
  ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
  ctx.interpolationQuality = .high
  let s = CGFloat(size) * scale, o = (CGFloat(size) - s) / 2
  let r = CGRect(x: o, y: o, width: s, height: s)
  // corners outside the original rounded tile become plain white (iOS rounds the icon itself)
  ctx.addPath(CGPath(roundedRect: r, cornerWidth: s * 0.11, cornerHeight: s * 0.11, transform: nil))
  ctx.clip()
  ctx.draw(crop, in: r)
  let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
}
render(1024, scale: 1.0, out: "icon-1024.png")
render(1024, scale: 0.80, out: "maskable-1024.png") // web maskable: keep everything inside the 80 % safe zone
