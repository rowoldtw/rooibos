// Draws Rooibos's app icon: a rooibos-red screen under a black menu bar, its top corners rounded, with one
// rounded corner drawn large in cream. Full bleed; macOS masks it to its rounded square.
//   swiftc -O scripts/draw-icon.swift -o /tmp/draw-icon && /tmp/draw-icon icon-1024.png
//   then sips each size into Rooibos.iconset and iconutil -c icns it into Resources/AppIcon.icns.
import AppKit
import CoreGraphics

let out = CommandLine.arguments[1]
let size: CGFloat = 1024
let cs = CGColorSpace(name: CGColorSpace.displayP3)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
  CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255, CGFloat(hex & 255) / 255, a])!
}
// y up. Full-bleed: macOS masks it to its rounded square.
let bar: CGFloat = 214          // the black menu bar
let radius: CGFloat = 150       // the screen's corners under it
ctx.setFillColor(c(0x000000)); ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))

func gradient(_ colors: [CGColor], from: CGPoint, to: CGPoint) {
  let g = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: nil)!
  ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
let screen = CGRect(x: 0, y: -radius, width: size, height: size - bar + radius)
let screenPath = CGPath(roundedRect: screen, cornerWidth: radius, cornerHeight: radius, transform: nil)

  ctx.saveGState(); ctx.addPath(screenPath); ctx.clip()
  gradient([c(0xD5643B), c(0xA8361F), c(0x6E1D10)], from: CGPoint(x: 0, y: size - bar), to: CGPoint(x: 0, y: 0))
  ctx.restoreGState()
  // The bar's notch, and one rounded corner drawn large in cream: the app in a stroke.
  let p = CGMutablePath()
  // Centred in the screen, its corner concentric with the screen's own.
  let top = size - bar - 170, x0: CGFloat = 300, y0: CGFloat = 250, r: CGFloat = 250
  p.move(to: CGPoint(x: x0, y: y0))
  p.addLine(to: CGPoint(x: x0, y: top - r))
  p.addArc(tangent1End: CGPoint(x: x0, y: top), tangent2End: CGPoint(x: x0 + r, y: top), radius: r)
  p.addLine(to: CGPoint(x: size - 300, y: top))
  ctx.saveGState()
  ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: c(0x3A0C05, 0.45))
  ctx.addPath(p); ctx.setStrokeColor(c(0xFBEFE3)); ctx.setLineWidth(96); ctx.setLineCap(.round); ctx.strokePath()
  ctx.restoreGState()

// A soft sheen on the screen's top edge.
ctx.saveGState(); ctx.addPath(screenPath); ctx.clip()
gradient([c(0xFFFFFF, 0.16), c(0xFFFFFF, 0)], from: CGPoint(x: 0, y: size - bar), to: CGPoint(x: 0, y: size - bar - 160))
ctx.restoreGState()

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))

