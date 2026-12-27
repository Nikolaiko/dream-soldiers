import AppKit
import ImageIO

let root = URL(fileURLWithPath: CommandLine.arguments[1])
struct Clip: Decodable {
  let durations: [Int]
  let row: Int
}
struct DataSet: Decodable { let clips: [Clip] }
let info = try! JSONDecoder().decode(
  DataSet.self, from: Data(contentsOf: root.appendingPathComponent("round/blue/animations.json")))
let names = ["Влево", "Вправо", "Вверх", "Вниз", "Атака", "Поражение", "Получение урона"]
let order = [1, 4, 0, 2, 3, 6, 5]
let w = 800
let h = 436
let bg = NSColor(srgbRed: 0.91, green: 0.934, blue: 0.888, alpha: 1)
let steel = NSColor(srgbRed: 0.08, green: 0.166, blue: 0.20, alpha: 1)
let amber = NSColor(srgbRed: 1, green: 0.765, blue: 0.333, alpha: 1)
func label(_ str: String, _ size: CGFloat, _ center: Int, _ y: Int, _ color: NSColor) {
  let font = NSFont.systemFont(ofSize: size, weight: .bold)
  let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
  (str as NSString).draw(
    at: NSPoint(
      x: CGFloat(center) - round((str as NSString).size(withAttributes: attrs).width / 2),
      y: CGFloat(y)), withAttributes: attrs)
}
for team in ["blue", "red"] {
  let atlases = ["round", "low"].map {
    NSImage(contentsOf: root.appendingPathComponent($0 + "/" + team + "/atlas.png"))!
  }
  var frames = [(Int, Int, Int)]()
  for r in order {
    for _ in 0..<(r == 5 ? 1 : 2) {
      for (col, delay) in info.clips[r].durations.enumerated() {
        frames.append((r, col, delay + (col == 7 ? (r == 4 ? 650 : r == 6 ? 800 : 0) : 0)))
      }
      if r == 5 { frames.append((5, 8, 600)) }
    }
  }
  let file = root.appendingPathComponent("preview-" + team + ".gif")
  let writer = CGImageDestinationCreateWithURL(
    file as CFURL, "com.compuserve.gif" as CFString, frames.count, nil)!
  let gifKey = kCGImagePropertyGIFDictionary
  CGImageDestinationSetProperties(
    writer, [gifKey: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
  for (r, c, ms) in frames {
    autoreleasepool {
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
      )!
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
      NSGraphicsContext.current!.imageInterpolation = .high
      bg.setFill()
      NSRect(x: 0, y: 0, width: w, height: h).fill()
      steel.withAlphaComponent(0.15).setFill()
      NSRect(x: 400, y: 78, width: 1, height: 332).fill()
      for (i, pic) in atlases.enumerated() {
        let center = i * 400 + 200
        label(i == 0 ? "Круглая башня" : "Низкий силуэт", 22, center, 386, steel)
        if c == 8 { continue }
        if r != 5 || c < 5 {
          let radius = (r == 2 || r == 3) ? 108 : 132
          steel.withAlphaComponent(0.135).setFill()
          NSBezierPath(
            ovalIn: NSRect(
              x: center - radius + ((i == 1 && r != 2 && r != 3) ? (r == 0 ? 14 : -14) : 0),
              y: i == 0 ? 123 : 129, width: radius * 2, height: 26)
          ).fill()
        }
        pic.draw(
          in: NSRect(x: center - 192, y: 37, width: 384, height: 384),
          from: NSRect(x: 512 * c, y: (6 - r) * 512, width: 512, height: 512),
          operation: .sourceOver, fraction: 1)
      }
      steel.setFill()
      NSRect(x: 0, y: 0, width: w, height: 54).fill()
      label(names[r], 20, 400, 15, amber)
      for i in 0..<7 {
        (order[i] == r ? amber : bg.withAlphaComponent(0.32)).setFill()
        NSRect(x: 25 + i * 21, y: 25, width: 15, height: 4).fill()
      }
      label("DREAM SOLDIERS", 14, 707, 19, bg)
      NSGraphicsContext.restoreGraphicsState()
      let metadata = [gifKey: [kCGImagePropertyGIFDelayTime: Double(ms) / 1000]] as CFDictionary
      CGImageDestinationAddImage(writer, rep.cgImage!, metadata)
    }
  }
  precondition(CGImageDestinationFinalize(writer))
  let result = CGImageSourceCreateWithURL(file as CFURL, nil)!
  precondition(CGImageSourceGetCount(result) == frames.count)
  print(team, frames.count)
}
