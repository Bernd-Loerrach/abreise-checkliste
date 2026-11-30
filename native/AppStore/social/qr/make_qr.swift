// Makes a QR code PNG with a caption. Usage: swift make_qr.swift <url> <caption> <out.png> [r g b caption colour 0-1]
import AppKit
import CoreImage

let a = CommandLine.arguments
let url = a[1], caption = a[2], out = a[3]
let rgb = a.count >= 7 ? a[4...6].map { CGFloat(Double($0)!) } : [0.05, 0.47, 0.29]
let f = CIFilter(name: "CIQRCodeGenerator")!
f.setValue(url.data(using: .utf8), forKey: "inputMessage")
f.setValue("M", forKey: "inputCorrectionLevel")
let qr = f.outputImage!
let ctx = CIContext()
let cg = ctx.createCGImage(qr, from: qr.extent)!   // 1 px per module

let W = 1200, H = 1420, qrSize = 1000
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let g = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = g
NSColor.white.setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
g.imageInterpolation = .none
g.cgContext.interpolationQuality = .none
g.cgContext.draw(cg, in: CGRect(x: (W - qrSize) / 2, y: H - qrSize - 100, width: qrSize, height: qrSize))
let p = NSMutableParagraphStyle(); p.alignment = .center
let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 76, weight: .semibold),
    .foregroundColor: NSColor(red: rgb[0], green: rgb[1], blue: rgb[2], alpha: 1), .paragraphStyle: p]
(caption as NSString).draw(in: NSRect(x: 0, y: 110, width: W, height: 110), withAttributes: attrs)
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote", out)
