import AppKit
import CoreGraphics
// Web icons: the new app icon + blue "WEB" corner ribbon (same look as the old SVG ribbon).
let base = NSImage(contentsOfFile: "icon-1024.png")!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
func render(_ size: Int, inset: CGFloat, out: String) {
  let cs = CGColorSpace(name: CGColorSpace.sRGB)!
  let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
  ctx.interpolationQuality = .high
  let s = CGFloat(size) * inset, o = (CGFloat(size) - s) / 2
  let r = CGRect(x: o, y: o, width: s, height: s)
  ctx.draw(base, in: r)
  // ribbon, in 512-unit coordinates of the icon square (origin top-left like the SVG)
  ctx.saveGState()
  ctx.addPath(CGPath(roundedRect: r, cornerWidth: s * 0.2227, cornerHeight: s * 0.2227, transform: nil)); ctx.clip()
  let u = s / 512
  ctx.translateBy(x: o + 438 * u, y: o + s - 74 * u)   // flip: CG origin is bottom-left
  ctx.rotate(by: -.pi / 4)
  ctx.setFillColor(CGColor(red: 0x1f/255, green: 0x6f/255, blue: 0xd1/255, alpha: 1))
  ctx.fill(CGRect(x: -170 * u, y: -34 * u, width: 340 * u, height: 68 * u))
  ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.35))
  ctx.fill(CGRect(x: -170 * u, y: 30 * u, width: 340 * u, height: 4 * u))
  let font = NSFont.systemFont(ofSize: 38 * u, weight: .black)
  let str = NSAttributedString(string: "WEB", attributes: [.font: font, .foregroundColor: NSColor.white, .kern: 3 * u])
  let line = CTLineCreateWithAttributedString(str)
  let b = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
  ctx.textPosition = CGPoint(x: -b.width / 2, y: -b.height / 2 - b.origin.y)
  CTLineDraw(line, ctx)
  ctx.restoreGState()
  let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
  try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
}
render(512, inset: 1, out: "web-512.png")
render(192, inset: 1, out: "web-192.png")
render(180, inset: 1, out: "web-180.png")
render(512, inset: 0.8, out: "web-maskable.png")
