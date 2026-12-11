import AppKit
import AVFoundation

// Usage: swift video.swift <render-dir> <app-icon.png> <out.mov>
// Builds a 1920x1080, 30 fps App Store app preview with a silent stereo AAC track.
let args = CommandLine.arguments
let renderDir = URL(fileURLWithPath: args[1])
let icon = NSImage(contentsOfFile: args[2])!
let outURL = URL(fileURLWithPath: args[3])

let CW: CGFloat = 2880, CH: CGFloat = 1620 // design canvas (16:9)
let VW = 1920, VH = 1080, FPS: Int32 = 30

func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
  NSColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255,
          blue: CGFloat(v & 0xff) / 255, alpha: a)
}
func font(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
  let base = NSFont.systemFont(ofSize: size, weight: weight)
  if let d = base.fontDescriptor.withDesign(.rounded) { return NSFont(descriptor: d, size: size) ?? base }
  return base
}
func text(_ s: String, _ f: NSFont, _ c: NSColor, lineHeight: CGFloat = 1.0, align: NSTextAlignment = .left) -> NSAttributedString {
  let p = NSMutableParagraphStyle()
  p.lineHeightMultiple = lineHeight
  p.alignment = align
  return NSAttributedString(string: s, attributes: [.font: font(f.pointSize, f.weight), .foregroundColor: c, .paragraphStyle: p])
}
extension NSFont { var weight: NSFont.Weight {
  let traits = fontDescriptor.object(forKey: .traits) as? [NSFontDescriptor.TraitKey: Any]
  return NSFont.Weight(rawValue: traits?[.weight] as? CGFloat ?? 0)
} }

struct Look {
  let bg: (NSColor, NSColor); let ink: NSColor; let soft: NSColor; let accent: NSColor
  let headline: String; let sub: String; let bullets: [String]; let keycap: String?
}

let lookHistory = Look(bg: (hex(0xF3F7FF), hex(0xD9E6FF)), ink: hex(0x0B1530), soft: hex(0x0B1530, 0.62), accent: hex(0x2F6BFF),
  headline: "Everything you copy.\nOne shortcut away.", sub: "ClipHub keeps a searchable history of your clipboard, right in the menu bar.", bullets: [], keycap: "⇧  ⌘  C")
let lookSearch = Look(bg: (hex(0x0E1426), hex(0x1E2A4A)), ink: .white, soft: NSColor(white: 1, alpha: 0.66), accent: hex(0x6EA1FF),
  headline: "Find any clip\nin seconds.", sub: "Just start typing. ClipHub searches your whole history instantly.", bullets: [], keycap: nil)
let lookActions = Look(bg: (hex(0x3A7BFF), hex(0x6A4CFF)), ink: .white, soft: NSColor(white: 1, alpha: 0.82), accent: .white,
  headline: "Paste, pin or delete\nin one click.", sub: "Pin the clips you use every day so they're always at hand.", bullets: [], keycap: nil)
let lookPrivate = Look(bg: (hex(0x101418), hex(0x1C2733)), ink: .white, soft: NSColor(white: 1, alpha: 0.66), accent: hex(0x4CD08A),
  headline: "Private\nby design.", sub: "Your clipboard never leaves your Mac.", bullets: ["Stored only on your Mac", "No internet connection", "No accounts, no tracking"], keycap: nil)

func makeCanvas(_ draw: () -> Void) -> CGImage {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(CW), pixelsHigh: Int(CH), bitsPerSample: 8,
                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                             bytesPerRow: 0, bitsPerPixel: 0)!
  rep.size = NSSize(width: CW, height: CH)
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  NSGraphicsContext.current?.imageInterpolation = .high
  draw()
  NSGraphicsContext.restoreGraphicsState()
  return rep.cgImage!
}

func slide(_ look: Look, shot shotFile: String, shotWidth: CGFloat) -> CGImage {
  makeCanvas {
    NSGradient(starting: look.bg.0, ending: look.bg.1)!.draw(in: NSRect(x: 0, y: 0, width: CW, height: CH), angle: -60)
    NSGradient(colors: [look.accent.withAlphaComponent(0.28), look.accent.withAlphaComponent(0)])!
      .draw(in: NSBezierPath(ovalIn: NSRect(x: 1450, y: 60, width: 1500, height: 1500)), relativeCenterPosition: .zero)

    let shot = NSImage(contentsOf: renderDir.appendingPathComponent(shotFile))!
    let px = shot.representations.first!
    let sw = shotWidth, sh = sw * CGFloat(px.pixelsHigh) / CGFloat(px.pixelsWide)
    let r = NSRect(x: 2110 - sw / 2, y: (CH - sh) / 2, width: sw, height: sh)
    let radius: CGFloat = 40
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35); shadow.shadowBlurRadius = 90
    shadow.shadowOffset = NSSize(width: 0, height: -30); shadow.set()
    (shotFile.contains("dark") ? hex(0x1E1E1E) : NSColor.white).setFill()
    NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).addClip()
    shot.draw(in: r)
    NSGraphicsContext.restoreGraphicsState()

    let left: CGFloat = 220
    var top: CGFloat = 290
    icon.draw(in: NSRect(x: left, y: CH - top - 110, width: 110, height: 110))
    text("ClipHub", font(58, .semibold), look.ink).draw(at: NSPoint(x: left + 140, y: CH - top - 86))
    top += 230
    let h = text(look.headline, font(132, .bold), look.ink)
    let hr = h.boundingRect(with: NSSize(width: 1250, height: 1000), options: [.usesLineFragmentOrigin])
    h.draw(with: NSRect(x: left, y: CH - top - hr.height, width: 1250, height: hr.height), options: [.usesLineFragmentOrigin])
    top += hr.height + 60
    let s = text(look.sub, font(54, .regular), look.soft, lineHeight: 1.18)
    let sr = s.boundingRect(with: NSSize(width: 1050, height: 600), options: [.usesLineFragmentOrigin])
    s.draw(with: NSRect(x: left, y: CH - top - sr.height, width: 1050, height: sr.height), options: [.usesLineFragmentOrigin])
    top += sr.height + 70
    for b in look.bullets {
      let dot = NSRect(x: left, y: CH - top - 62, width: 62, height: 62)
      look.accent.setFill(); NSBezierPath(ovalIn: dot).fill()
      text("✓", font(40, .bold), hex(0x0E1A12)).draw(at: NSPoint(x: dot.minX + 17, y: dot.minY + 6))
      text(b, font(52, .medium), look.ink).draw(at: NSPoint(x: left + 95, y: CH - top - 64))
      top += 100
    }
    if let k = look.keycap {
      let label = text(k, font(60, .semibold), look.accent)
      let size = label.size()
      let cap = NSRect(x: left, y: CH - top - 120, width: size.width + 90, height: 120)
      NSColor.white.withAlphaComponent(0.9).setFill()
      NSBezierPath(roundedRect: cap, xRadius: 30, yRadius: 30).fill()
      look.accent.withAlphaComponent(0.35).setStroke()
      let border = NSBezierPath(roundedRect: cap, xRadius: 30, yRadius: 30); border.lineWidth = 4; border.stroke()
      label.draw(at: NSPoint(x: cap.minX + 45, y: cap.minY + (120 - size.height) / 2))
    }
  }
}

func endCard() -> CGImage {
  makeCanvas {
    NSGradient(starting: hex(0x3A7BFF), ending: hex(0x6A4CFF))!.draw(in: NSRect(x: 0, y: 0, width: CW, height: CH), angle: -60)
    let iconSize: CGFloat = 380
    icon.draw(in: NSRect(x: (CW - iconSize) / 2, y: CH / 2 + 60, width: iconSize, height: iconSize))
    let title = text("ClipHub", font(170, .bold), .white, align: .center)
    title.draw(with: NSRect(x: 0, y: CH / 2 - 190, width: CW, height: 220), options: [.usesLineFragmentOrigin])
    let tag = text("Copy once. Paste anything.", font(70, .medium), NSColor(white: 1, alpha: 0.85), align: .center)
    tag.draw(with: NSRect(x: 0, y: CH / 2 - 330, width: CW, height: 110), options: [.usesLineFragmentOrigin])
  }
}

// Timeline: (image, scene id, hold seconds, fade-in seconds)
struct Key { let image: CGImage; let scene: Int; let hold: Double; let fade: Double }
var keys: [Key] = []
keys.append(Key(image: slide(lookHistory, shot: "popup-light.png", shotWidth: 780), scene: 0, hold: 3.6, fade: 0))
let typingHolds = [1.0, 0.35, 0.35, 0.35, 2.4]
for (i, hold) in typingHolds.enumerated() {
  keys.append(Key(image: slide(lookSearch, shot: "typing-\(i)-dark.png", shotWidth: 780), scene: 1, hold: hold, fade: i == 0 ? 0.5 : 0.08))
}
keys.append(Key(image: slide(lookActions, shot: "reveal-light.png", shotWidth: 1150), scene: 2, hold: 3.6, fade: 0.5))
keys.append(Key(image: slide(lookPrivate, shot: "popup-dark.png", shotWidth: 780), scene: 3, hold: 3.6, fade: 0.5))
keys.append(Key(image: endCard(), scene: 4, hold: 3.2, fade: 0.5))

var starts: [Double] = []
var t = 0.0
for k in keys { starts.append(t); t += k.hold }
let total = t
var sceneStart: [Int: Double] = [:], sceneEnd: [Int: Double] = [:]
for (i, k) in keys.enumerated() {
  sceneStart[k.scene] = min(sceneStart[k.scene] ?? .infinity, starts[i])
  sceneEnd[k.scene] = max(sceneEnd[k.scene] ?? 0, starts[i] + k.hold)
}
print(String(format: "duration %.2fs", total))

// --- Video ---
let videoURL = outURL.deletingLastPathComponent().appendingPathComponent("video-only.mov")
try? FileManager.default.removeItem(at: videoURL)
let writer = try! AVAssetWriter(outputURL: videoURL, fileType: .mov)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
  AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: VW, AVVideoHeightKey: VH,
  AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 14_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                                    AVVideoExpectedSourceFrameRateKey: FPS]
])
input.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
  kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: VW, kCVPixelBufferHeightKey as String: VH
])
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)

func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }

func draw(_ img: CGImage, in ctx: CGContext, scale: Double, alpha: Double) {
  let w = Double(VW) * scale, h = Double(VH) * scale
  ctx.setAlpha(CGFloat(alpha))
  ctx.draw(img, in: CGRect(x: (Double(VW) - w) / 2, y: (Double(VH) - h) / 2, width: w, height: h))
}

let frameCount = Int((total * Double(FPS)).rounded())
for f in 0..<frameCount {
  let time = Double(f) / Double(FPS)
  var idx = keys.count - 1
  for i in 0..<keys.count where time < starts[i] + keys[i].hold { idx = i; break }
  while !input.isReadyForMoreMediaData { usleep(2000) }
  var pb: CVPixelBuffer?
  CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
  let buffer = pb!
  CVPixelBufferLockBaseAddress(buffer, [])
  let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: VW, height: VH, bitsPerComponent: 8,
                      bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
  ctx.interpolationQuality = .high
  func zoom(_ i: Int) -> Double {
    let s = keys[i].scene
    let p = (time - sceneStart[s]!) / (sceneEnd[s]! - sceneStart[s]!)
    return 1.0 + 0.03 * min(max(p, 0), 1)
  }
  let k = keys[idx]
  let into = time - starts[idx]
  if idx > 0 && k.fade > 0 && into < k.fade {
    draw(keys[idx - 1].image, in: ctx, scale: zoom(idx - 1), alpha: 1)
    draw(k.image, in: ctx, scale: zoom(idx), alpha: ease(into / k.fade))
  } else {
    draw(k.image, in: ctx, scale: zoom(idx), alpha: 1)
  }
  // Fade in from black at the start and out at the end.
  let edge = min(time / 0.4, (total - time) / 0.5, 1)
  if edge < 1 { ctx.setAlpha(CGFloat(1 - max(edge, 0))); ctx.setFillColor(.black); ctx.fill(CGRect(x: 0, y: 0, width: VW, height: VH)) }
  CVPixelBufferUnlockBaseAddress(buffer, [])
  adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: FPS))
}
input.markAsFinished()
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
precondition(writer.status == .completed, "video failed: \(String(describing: writer.error))")

// --- Silent stereo AAC track ---
let audioURL = outURL.deletingLastPathComponent().appendingPathComponent("silence.m4a")
try? FileManager.default.removeItem(at: audioURL)
do {
  let file = try AVAudioFile(forWriting: audioURL, settings: [
    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000
  ])
  let fmt = file.processingFormat
  let chunk: AVAudioFrameCount = 4096
  var remaining = AVAudioFrameCount(total * 48_000) + 4096
  while remaining > 0 {
    let n = min(chunk, remaining)
    let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: n)!
    buf.frameLength = n // zero-filled
    try file.write(from: buf)
    remaining -= n
  }
}

// --- Mux ---
let comp = AVMutableComposition()
let vAsset = AVURLAsset(url: videoURL), aAsset = AVURLAsset(url: audioURL)
let sem = DispatchSemaphore(value: 0)
Task {
  do {
  let vTrack = try await vAsset.loadTracks(withMediaType: .video).first!
  let aTrack = try await aAsset.loadTracks(withMediaType: .audio).first!
  let duration = try await vAsset.load(.duration)
  let range = CMTimeRange(start: .zero, duration: duration)
  try comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!.insertTimeRange(range, of: vTrack, at: .zero)
  try comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!.insertTimeRange(range, of: aTrack, at: .zero)
  try? FileManager.default.removeItem(at: outURL)
  let export = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough)!
  try await export.export(to: outURL, as: .mov)
  } catch { print("mux failed:", error) }
  sem.signal()
}
sem.wait()
try? FileManager.default.removeItem(at: videoURL)
try? FileManager.default.removeItem(at: audioURL)
print("wrote", outURL.path)
