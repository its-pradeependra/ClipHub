import AppKit

// Usage: swift compose.swift <render-dir> <app-icon.png> <out-dir>
let args = CommandLine.arguments
let renderDir = URL(fileURLWithPath: args[1])
let icon = NSImage(contentsOfFile: args[2])!
let outDir = URL(fileURLWithPath: args[3])
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let W: CGFloat = 2880, H: CGFloat = 1800

func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
  NSColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
          blue: CGFloat(v & 0xff) / 255, alpha: a)
}

struct Slide {
  let file: String
  let shot: String
  let shotWidth: CGFloat
  let bg: (NSColor, NSColor)
  let ink: NSColor
  let soft: NSColor
  let accent: NSColor
  let headline: String
  let sub: String
  let bullets: [String]
  let keycap: String?
}

let slides = [
  Slide(file: "1-history.png", shot: "popup-light.png", shotWidth: 860,
        bg: (hex(0xF3F7FF), hex(0xD9E6FF)), ink: hex(0x0B1530), soft: hex(0x0B1530, 0.62), accent: hex(0x2F6BFF),
        headline: "Everything you copy.\nOne shortcut away.",
        sub: "ClipHub keeps a searchable history of your clipboard, right in the menu bar.",
        bullets: [], keycap: "⇧  ⌘  C"),
  Slide(file: "2-search.png", shot: "search-dark.png", shotWidth: 1080,
        bg: (hex(0x0E1426), hex(0x1E2A4A)), ink: .white, soft: NSColor(white: 1, alpha: 0.66), accent: hex(0x6EA1FF),
        headline: "Find any clip\nin seconds.",
        sub: "Just start typing. ClipHub searches your whole history instantly.",
        bullets: [], keycap: nil),
  Slide(file: "3-actions.png", shot: "reveal-light.png", shotWidth: 1150,
        bg: (hex(0x3A7BFF), hex(0x6A4CFF)), ink: .white, soft: NSColor(white: 1, alpha: 0.82), accent: .white,
        headline: "Paste, pin or delete\nin one click.",
        sub: "Pin the clips you use every day so they're always at hand.",
        bullets: [], keycap: nil),
  Slide(file: "4-private.png", shot: "popup-dark.png", shotWidth: 860,
        bg: (hex(0x101418), hex(0x1C2733)), ink: .white, soft: NSColor(white: 1, alpha: 0.66), accent: hex(0x4CD08A),
        headline: "Private\nby design.",
        sub: "Your clipboard never leaves your Mac.",
        bullets: ["Stored only on your Mac", "No internet connection", "No accounts, no tracking"], keycap: nil)
]

func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
  let base = NSFont.systemFont(ofSize: size, weight: weight)
  if let rounded = base.fontDescriptor.withDesign(.rounded) {
    return NSFont(descriptor: rounded, size: size) ?? base
  }
  return base
}

func text(_ s: String, _ f: NSFont, _ c: NSColor, lineHeight: CGFloat = 1.08) -> NSAttributedString {
  let p = NSMutableParagraphStyle()
  p.lineHeightMultiple = lineHeight
  return NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c, .paragraphStyle: p])
}

for slide in slides {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                             bytesPerRow: 0, bitsPerPixel: 0)!
  rep.size = NSSize(width: W, height: H)
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  NSGraphicsContext.current?.imageInterpolation = .high

  // Background.
  NSGradient(starting: slide.bg.0, ending: slide.bg.1)!.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -60)
  // Soft glow behind the screenshot.
  let glow = NSGradient(colors: [slide.accent.withAlphaComponent(0.28), slide.accent.withAlphaComponent(0)])!
  glow.draw(in: NSBezierPath(ovalIn: NSRect(x: 1500, y: 150, width: 1500, height: 1500)), relativeCenterPosition: .zero)

  // Screenshot (right side) with rounded corners and shadow.
  let shot = NSImage(contentsOf: renderDir.appendingPathComponent(slide.shot))!
  let px = shot.representations.first!
  let aspect = CGFloat(px.pixelsHigh) / CGFloat(px.pixelsWide)
  let sw = slide.shotWidth, sh = sw * aspect
  let rightCenterX: CGFloat = 2110
  let shotRect = NSRect(x: rightCenterX - sw / 2, y: (H - sh) / 2, width: sw, height: sh)
  let radius: CGFloat = 40
  NSGraphicsContext.saveGraphicsState()
  let shadow = NSShadow()
  shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
  shadow.shadowBlurRadius = 90
  shadow.shadowOffset = NSSize(width: 0, height: -30)
  shadow.set()
  (slide.shot.contains("dark") ? hex(0x1E1E1E) : NSColor.white).setFill()
  NSBezierPath(roundedRect: shotRect, xRadius: radius, yRadius: radius).fill()
  NSGraphicsContext.restoreGraphicsState()
  NSGraphicsContext.saveGraphicsState()
  NSBezierPath(roundedRect: shotRect, xRadius: radius, yRadius: radius).addClip()
  shot.draw(in: shotRect)
  NSGraphicsContext.restoreGraphicsState()
  NSColor(white: slide.ink == .white ? 1 : 0, alpha: 0.10).setStroke()
  let border = NSBezierPath(roundedRect: shotRect.insetBy(dx: 1, dy: 1), xRadius: radius, yRadius: radius)
  border.lineWidth = 3
  border.stroke()

  // Left column.
  let left: CGFloat = 220
  let colWidth: CGFloat = 1200
  var top: CGFloat = 330 // distance from top edge

  // Brand row.
  icon.draw(in: NSRect(x: left, y: H - top - 110, width: 110, height: 110))
  text("ClipHub", font(58, .semibold), slide.ink).draw(at: NSPoint(x: left + 140, y: H - top - 86))
  top += 230

  // Headline.
  let headline = text(slide.headline, font(132, .bold), slide.ink, lineHeight: 1.0)
  let hRect = headline.boundingRect(with: NSSize(width: colWidth, height: 1000), options: [.usesLineFragmentOrigin])
  headline.draw(with: NSRect(x: left, y: H - top - hRect.height, width: colWidth, height: hRect.height),
                options: [.usesLineFragmentOrigin])
  top += hRect.height + 60

  // Subtitle.
  let sub = text(slide.sub, font(54, .regular), slide.soft, lineHeight: 1.18)
  let sRect = sub.boundingRect(with: NSSize(width: 1050, height: 600), options: [.usesLineFragmentOrigin])
  sub.draw(with: NSRect(x: left, y: H - top - sRect.height, width: 1050, height: sRect.height),
           options: [.usesLineFragmentOrigin])
  top += sRect.height + 70

  // Bullets.
  for bullet in slide.bullets {
    let dot = NSRect(x: left, y: H - top - 62, width: 62, height: 62)
    slide.accent.setFill()
    NSBezierPath(ovalIn: dot).fill()
    text("✓", font(40, .bold), hex(0x0E1A12)).draw(at: NSPoint(x: dot.minX + 17, y: dot.minY + 6))
    text(bullet, font(52, .medium), slide.ink).draw(at: NSPoint(x: left + 95, y: H - top - 64))
    top += 100
  }

  // Keycap.
  if let keycap = slide.keycap {
    let label = text(keycap, font(60, .semibold), slide.accent)
    let size = label.size()
    let cap = NSRect(x: left, y: H - top - 120, width: size.width + 90, height: 120)
    NSColor.white.withAlphaComponent(0.9).setFill()
    NSBezierPath(roundedRect: cap, xRadius: 30, yRadius: 30).fill()
    slide.accent.withAlphaComponent(0.35).setStroke()
    let capBorder = NSBezierPath(roundedRect: cap, xRadius: 30, yRadius: 30)
    capBorder.lineWidth = 4
    capBorder.stroke()
    label.draw(at: NSPoint(x: cap.minX + 45, y: cap.minY + (120 - size.height) / 2))
  }

  NSGraphicsContext.restoreGraphicsState()
  try! rep.representation(using: .png, properties: [:])!.write(to: outDir.appendingPathComponent(slide.file))
  print("wrote", slide.file)
}
