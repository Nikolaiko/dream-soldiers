import CoreGraphics
import Foundation
import ImageIO

typealias Point = (Int, Int)
let W = 3840
let H = 2160
let U = 240.0
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
func context(_ w: Int, _ h: Int) -> CGContext {
  let ctx = CGContext(
    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 4 * w, space: sRGB,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  ctx.translateBy(x: 0, y: CGFloat(h))
  ctx.scaleBy(x: 1, y: -1)
  ctx.interpolationQuality = .high
  return ctx
}
func read(_ f: String) -> CGImage {
  CGImageSourceCreateImageAtIndex(
    CGImageSourceCreateWithURL(URL(fileURLWithPath: f) as CFURL, nil)!, 0, nil)!
}
func draw(_ c: CGContext, _ im: CGImage, _ x: Double, _ y: Double, _ w: Double, _ h: Double) {
  c.saveGState()
  c.translateBy(x: x, y: y + h)
  c.scaleBy(x: 1, y: -1)
  c.draw(im, in: CGRect(x: 0, y: 0, width: w, height: h))
  c.restoreGState()
}
func save(_ c: CGContext, _ f: String) {
  let dst = CGImageDestinationCreateWithURL(
    URL(fileURLWithPath: f) as CFURL,
    f.hasSuffix(".png") ? "public.png" as CFString : "public.jpeg" as CFString, 1, nil)!
  CGImageDestinationAddImage(
    dst, c.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.93] as CFDictionary)
  precondition(CGImageDestinationFinalize(dst))
}
func tint(_ n: Int, _ a: Double = 1) -> CGColor {
  CGColor(
    colorSpace: sRGB,
    components: [Double(n >> 16) / 255, Double((n >> 8) & 255) / 255, Double(n & 255) / 255, a])!
}
var seed: UInt64 = 1234
func rnd(_ x: Double = 1) -> Double {
  seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
  return Double(seed >> 40) * (x / 16_777_216)
}
func sq(_ n: Double) -> Double { n * n }
func clip(_ v: Double) -> Double { max(0, min(1, v)) }
func bt(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v))) }
func wave(_ x: Double, _ y: Double) -> Double {
  return sin(x / 57 + y / 85) * 0.43 + sin(y / 29 - x / 27) * 0.21 + sin(x / 18 + y / 11) * 0.135
    + sin(x / 10 - y / 8) * 0.10 + sin(x / 5 + y / 4) * 0.08 + sin(x / 2 - y / 3) * 0.045
}

struct Layouts: Decodable {
  let rows: Int, columns: Int, tilePixels: Int
  let maps: [Map]
  struct Map: Decodable {
    let image: String, rows: [String]
  }
}

// Grid coordinates start at the upper left. Road control points can be one cell
// off screen so every road reaching an edge continues cleanly to the crop.
struct Field {
  let id: String
  let roads: [[Point]], bridges: [Point]
  let trees: [Point], rocks: [Point], types: [Int], rows: [String]
  init(_ name: String, _ roads: [[Point]], _ types: [Int]) {
    guard let map = layouts.maps.first(where: { $0.image == name + ".png" }) else {
      fatalError("Missing " + name)
    }
    precondition(map.rows.count == 9 && map.rows.allSatisfy { $0.count == 16 })
    func cells(_ symbol: Character) -> [Point] {
      var result: [Point] = []
      for (y, row) in map.rows.enumerated() {
        for (x, cell) in row.enumerated() where cell == symbol { result.append((x, y)) }
      }
      return result
    }
    id = name
    self.roads = roads
    self.bridges = cells("+")
    trees = cells("F")
    rocks = cells("R")
    self.types = types
    rows = map.rows
  }
}
let layouts = try JSONDecoder().decode(
  Layouts.self, from: Data(contentsOf: URL(fileURLWithPath: "layouts.json")))
precondition(layouts.columns == 16 && layouts.rows == 9 && layouts.tilePixels == 240)
let fields: [Field] = [
  Field(
    "01-meadow",
    [
      [(-1, 5), (4, 5), (4, 3), (11, 3), (11, 5), (16, 5)],
      [(8, -1), (8, 6), (6, 6), (6, 9)],
    ], [0, 1, 0, 1, 2]),
  Field(
    "02-bridges",
    [
      [(3, 4), (3, 2), (12, 2), (12, 6), (3, 6), (3, 4)],
      [(-1, 4), (3, 4)], [(12, 4), (16, 4)],
    ], [0, 1, 2, 2, 3]),
  Field(
    "03-pass",
    [
      [(2, -1), (2, 3), (6, 3), (6, 6)],
      [(-1, 6), (10, 6), (10, 2), (16, 2)], [(13, 9), (13, 2)],
    ], [3, 3, 2, 3, 2]),
  Field(
    "04-bay",
    [
      [(-1, 2), (5, 2), (5, 4), (10, 4), (10, 1), (16, 1)],
      [(2, 9), (2, 6), (7, 6), (7, 4)],
    ], [5, 4, 5, 4, 2]),
]
let grass = read("source/grass.png")
let props = read("source/sprites.png")
let tiles: [CGImage] = (0..<9).map { i in
  let rect = CGRect(x: (i % 3) * 418, y: (i / 3) * 418, width: 418, height: 418)
  return props.cropping(to: rect)!
}
let preview = context(1944, 1104)
preview.setFillColor(tint(0x192737))
preview.fill(CGRect(x: 0, y: 0, width: 1944, height: 1104))
func dist(_ x: Double, _ y: Double, _ x0: Double, _ x1: Double, _ y0: Double, _ y1: Double)
  -> Double
{
  let a = max(x0 - x, x - x1)
  let b = max(y0 - y, y - y1)
  return sqrt(sq(max(0, a)) + sq(max(0, b))) + min(0, max(a, b))
}

func smin(_ a: Double, _ b: Double, _ k: Double) -> Double {
  min(a, b) - sq(max(0, k - abs(a - b))) / (4 * k)
}
func coast(_ x: Double, _ y: Double, _ kind: Int) -> Double {
  if kind == 1 {
    let d1 = dist(x, y, 6, 6, -3, 4)
    let d2 = dist(x, y, 6, 9, 4, 4)
    let d3 = dist(x, y, 9, 9, 4, 12)
    let d = min(d1, d2, d3) - 0.47
    if x > 6 && x < 9 && y < 4 {
      let w = clip(min(x - 6, 9 - x, 4 - y) * 4)
      return d * (1 - w) + min(d, 0.36 - dist(x, y, 6.83, 12, -5, 3.17)) * w
    }
    if x > 6 && x < 9 && y > 4 {
      let w = clip(min(x - 6, 9 - x, y - 4) * 4)
      return d * (1 - w) + min(d, 0.36 - dist(x, y, -4, 8.17, 4.83, 20)) * w
    }
    return d
  }
  let a = dist(x, y, 8.75, 19, 7.75, 12)
  let b = dist(x, y, 10.75, 19, 5.75, 12)
  let c = dist(x, y, 12.75, 19, 4.75, 12)
  let d = dist(x, y, 14.75, 19, 3.75, 12)
  return smin(smin(smin(a, b, 0.67), c, 0.63), d, 0.63) - 1.2
}
func blend(_ start: SIMD3<Double>, _ end: SIMD3<Double>, _ t: Double) -> SIMD3<Double> {
  start + (end - start) * clip(t)
}
func ground(_ ctx: CGContext, _ kind: Int) {
  ctx.saveGState()
  if kind == 1 || kind == 3 {
    ctx.translateBy(x: CGFloat(W), y: 0)
    ctx.scaleBy(x: -1, y: 1)
  }
  if kind > 1 {
    ctx.translateBy(x: -116, y: -159)
    ctx.scaleBy(x: 1.094, y: 1.094)
  }
  draw(ctx, grass, 0, 0, Double(W), Double(H))
  ctx.restoreGState()
  let pix = ctx.data!.assumingMemoryBound(to: UInt8.self)
  let base: [SIMD3<Double>] = [
    .init(166, 212, 92), .init(143, 208, 112), .init(126, 185, 132), .init(211, 192, 109),
  ]
  let contrast: [SIMD3<Double>] = [
    .init(1.05, 0.86, 0.70), .init(1.2, 0.93, 0.8), .init(1.28, 1.08, 0.94), .init(0.9, 1, 0.91),
  ]
  for j in 0..<H {
    let y = Double(j)
    let ty = y / U - 0.5
    for i in 0..<W {
      let x = Double(i)
      let tx = x / U - 0.5
      let k = (j * W + i) * 4
      let r = Double(pix[k])
      let g = Double(pix[k + 1])
      let b = Double(pix[k + 2])
      let bright = sin(x / 426 + y / 413) * 5 + sin(x / 173 - y / 251) * 4
      let grain = rnd(2) - 1
      let du = (x / Double(W) - 0.5)
      let dv = (y / Double(H) - 0.5)
      let shade = bright + grain - 30 * max(0, (du * du + dv * dv) - 0.16)
      var color = base[kind] + SIMD3<Double>(r - 191, g - 226, b - 55) * contrast[kind] + shade
      if kind == 1 || kind == 3 {
        let inland = coast(tx, ty, kind) * U
        if inland < 64 {
          let t = wave(x, y)
          let u = wave(y + 48, x + 101)
          let d = inland + 12 * t + 4 * u
          let luma = grain + 11 * t + 3 * u
          let sea = SIMD3<Double>(29, 134, 212)
          let azure = SIMD3<Double>(43, 178, 225)
          let teal = SIMD3<Double>(86, 219, 220)
          let sand = SIMD3<Double>(243, 208, 131)
          let dark = SIMD3<Double>(102, 79, 49)
          let south = coast(tx, ty + 0.02, kind) * U - inland
          let n = kind == 1 ? 0.80 : 1.26
          let level = d / n
          let onshore = min(12, 2.4 * max(0, -south))
          let deep = blend(sea, azure, 1 + level / (kind == 1 ? 145 : 390.0) + t * 0.1)
          let edge = blend(deep, teal, 1 + level / 63)
          color = blend(color, color * 0.89, (40 - level) / 28)
          color = blend(color, dark + luma, (23 - level) / 3)
          color = blend(color, SIMD3<Double>(168, 120, 67) + luma, (20 - level) / 3)
          color = blend(color, sand + luma, (16 - onshore - level) / 6)
          color = blend(color, SIMD3<Double>(254, 233, 165) + luma, (5 - onshore - level) / 14)
          let water = level + 21 + onshore + 5 * u
          let cyan = blend(edge, SIMD3<Double>(151, 245, 225), 1 + water / 28)
          color = blend(color, cyan + luma * 0.7, (5 - water) / 12)
          let foam = SIMD3<Double>(227, 254, 233)
          color = blend(color, foam, clip(1 - abs(water + 7) / 3) * clip(0.41 + 1.4 * t))
          color = blend(color, foam, clip(1 - abs(water + 20 + 6 * t) / 4) * clip(0.02 - 1.6 * u))
        }
      }
      pix[k] = bt(color.x)
      pix[k + 1] = bt(color.y)
      pix[k + 2] = bt(color.z)
    }
  }
}
func p(_ t: Point) -> CGPoint { point((Double(t.0) + 0.5) * U, (Double(t.1) + 0.5) * U) }
func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }
func blob(
  _ ctx: CGContext, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Int, _ a: Double
) {
  ctx.setFillColor(tint(color, a))
  ctx.fillEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
}
func box(
  _ ctx: CGContext, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ color: Int,
  _ a: Double = 1
) {
  ctx.setFillColor(tint(color, a))
  ctx.addPath(
    CGPath(
      roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r,
      transform: nil))
  ctx.fillPath()
}
func makePaths(_ f: Field) -> [CGPath] {
  f.roads.map { r in
    let path = CGMutablePath()
    path.move(to: p(r[0]))
    for i in 1..<(r.count - 1) {
      path.addArc(tangent1End: p(r[i]), tangent2End: p(r[i + 1]), radius: 0.59 * U)
    }
    if r.first! == r.last! { path.closeSubpath() } else { path.addLine(to: p(r.last!)) }
    return path
  }
}
func lakeDetails(_ c: CGContext, _ kind: Int) {
  guard kind == 1 || kind == 3 else { return }
  for _ in 0..<1200 {
    let x = rnd(Double(W))
    let y = rnd(Double(H))
    let orig = coast(x / U - 0.5, y / U - 0.5, kind)
    if orig < -0.24 {
      let l = 5 + rnd(28)
      let a = 0.2 + rnd(0.42)
      blob(c, x, y, l, 2 + rnd(4), 0xf0ffff, a)
      if rnd() > 0.6 { blob(c, x + 8, y + 7, 0.6 * l, 2, 0xffffff, a * 0.7) }
      if rnd() > 0.91 {
        blob(c, x + 4, y, 4, 0.5 * l, 0xffffff, 0.91)
        blob(c, x + 4, y, l, 4, 0xffffff, 0.90)
      }
    }
    if orig > 0.15 && orig < 0.24 && rnd() > 0.42 {
      let len = 4 + rnd(7)
      blob(c, x, y + 3, len * 1.6, len * 1.2, 0x523d2e, 0.42)
      blob(c, x, y, len * 1.55, len, 0xb59c78, 1)
      blob(c, x - 1, y - 1, len * 1.25, len * 0.82, 0xf3daac, 0.82)
    }
  }
}
func roads(_ c: CGContext, _ f: Field, _ kind: Int) {
  let paths = makePaths(f)
  func stroke(_ w: Double, _ color: Int, _ alpha: Double = 1) {
    c.setStrokeColor(tint(color, alpha))
    c.setLineWidth(w)
    c.setLineJoin(.round)
    for path in paths {
      c.addPath(path)
      c.strokePath()
    }
  }
  let apron = [0xccae77, 0xcebb8b, 0x9ca888, 0xdaaa6c][kind]
  let tarmac = [0x797788, 0x747988, 0x6a7281, 0x827378][kind]
  c.saveGState()
  c.translateBy(x: 1, y: 5)
  c.setShadow(offset: CGSize(width: 1, height: -3), blur: 11, color: tint(0x282620, 0.4))
  stroke(207, 0x534734, 0.65)
  c.restoreGState()
  stroke(212, 0x534436, 0.82)
  stroke(207, apron)
  stroke(192, 0x524c50)
  stroke(186, 0x99949b)
  stroke(181, 0x575560)
  stroke(173, tarmac)
  let concrete = paths.map {
    $0.copy(strokingWithWidth: 209, lineCap: .butt, lineJoin: .round, miterLimit: 4)
  }
  for poly in concrete {
    c.saveGState()
    c.addPath(poly)
    c.clip()
    for _ in 0..<1750 {
      let x = rnd(Double(W))
      let y = rnd(Double(H))
      let l = 2 + rnd(7)
      blob(c, x, y, l * 1.3, l, 0x24212c, 0.09)
      blob(c, x, y + 1.5, l, l * 0.72, 0xf6e5bb, 0.12)
    }
    c.restoreGState()
  }
  let data = c.data!.assumingMemoryBound(to: UInt8.self)
  for j in 0..<H {
    for i in 0..<W {
      let k = (j * W + i) * 4
      if !((92...163).contains(data[k]) && data[k + 1] < 152 && data[k + 2] > 90) { continue }
      let x = Double(i)
      let y = Double(j)
      let v = wave(x, y) * 8 + (rnd(12) - 6) + (rnd(8) - 4)
      for s in 0..<3 { data[k + s] = bt(Double(data[k + s]) + v) }
    }
  }
  for path in paths {
    let area = path.copy(strokingWithWidth: 173, lineCap: .butt, lineJoin: .round, miterLimit: 4)
    c.saveGState()
    c.addPath(area)
    c.clip()
    for _ in 0..<205 {
      let x = rnd(Double(W))
      let y = rnd(Double(H))
      let u = sin(rnd(7))
      let v = cos(rnd(7))
      let crack = CGMutablePath()
      crack.move(to: point(x, y))
      var pos = point(x, y)
      for _ in 0..<5 {
        pos = point(pos.x + u * 12 + rnd(16) - 8, pos.y + v * 12 + rnd(16) - 8)
        crack.addLine(to: pos)
      }
      c.setLineWidth(2)
      c.setStrokeColor(tint(0x201e2a, 0.18))
      c.addPath(crack)
      c.strokePath()
    }
    c.restoreGState()
  }
  // Clip the paint beneath junctions, letting both roads join cleanly.
  let rims = paths.map {
    $0.copy(strokingWithWidth: 148, lineCap: .butt, lineJoin: .round, miterLimit: 4)
  }
  for (i, path) in paths.enumerated() {
    c.saveGState()
    for (j, hole) in rims.enumerated() where i != j {
      c.addRect(CGRect(x: 0, y: 0, width: W, height: H))
      c.addPath(hole)
      c.clip(using: .evenOdd)
    }
    let outer = path.copy(strokingWithWidth: 154, lineCap: .butt, lineJoin: .round, miterLimit: 4)
    c.setLineWidth(6)
    c.addPath(outer)
    c.setStrokeColor(tint(0xfaf5e9, 0.93))
    c.strokePath()
    c.restoreGState()
    c.saveGState()
    c.setLineDash(phase: 18, lengths: [41, 31])
    c.setLineWidth(11)
    c.setLineCap(.butt)
    c.addPath(path)
    c.setStrokeColor(tint(0xfff9e9, 0.94))
    c.strokePath()
    c.restoreGState()
  }
  for b in f.bridges {
    let pos = p(b)
    c.saveGState()
    c.translateBy(x: pos.x, y: pos.y)
    for x in [-135.0, 135.0] {
      box(c, x - 2, -83, 5, 166, 1, 0x3e3a43)
      box(c, x + 3, -83, 3, 166, 1, 0xb9b9ba)
    }
    for y in [-100.0, 100.0] {
      c.saveGState()
      c.translateBy(x: 0, y: y)
      c.setShadow(offset: CGSize(width: 4, height: -7), blur: 7, color: tint(0x171831, 0.46))
      box(c, -158, -16, 316, 37, 8, 0x363840)
      c.restoreGState()
      c.saveGState()
      c.translateBy(x: 0, y: y)
      box(c, -155, -12, 310, 30, 7, 0x8c8c96)
      box(c, -152, -11, 304, 16, 5, 0xeae6de)
      box(c, -152, -8, 304, 12, 4, 0xcacdd0)
      for x in [-136.0, -48.0, 48.0, 136.0] {
        box(c, x - 15, -22, 30, 47, 5, 0x3d3f48)
        box(c, x - 12, -19, 24, 41, 4, 0x717583)
        box(c, x - 12, -19, 24, 29, 4, 0xfbf6e7)
        box(c, x - 11, -16, 22, 25, 3, 0xc8c8cc)
        box(c, x - 4, -7, 8, 7, 3, 0x797d88)
      }
      c.restoreGState()
    }
    c.restoreGState()
  }
}
func scenery(_ c: CGContext, _ f: Field) {
  for (isTree, objects) in [(true, f.trees), (false, f.rocks)] {
    for (n, obj) in objects.enumerated() {
      let id = isTree ? f.types[(n + Int(rnd(2))) % f.types.count] : [8, 6, 7, 8, 7, 6, 8][n % 7]
      let side = (isTree ? 227.0 : 219.0) + rnd(18)
      let dx = Double(obj.0) * U + U / 2 + rnd(7) - 3
      let dy = Double(obj.1) * U + U / 2 + rnd(6) - 3
      c.saveGState()
      c.setShadow(offset: CGSize(width: 8, height: -7), blur: 15, color: tint(0x21300f, 0.46))
      blob(c, dx + 8, dy + 69, side * 0.74, side * 0.24, 0x37420d, 0.29)
      c.restoreGState()
      c.saveGState()
      c.setShadow(offset: CGSize(width: 6, height: -9), blur: 5, color: tint(0x303119, 0.30))
      draw(c, tiles[id], dx - side / 2, dy - side / 2, side, side)
      c.restoreGState()
    }
  }
}
func validate(_ f: Field, _ kind: Int) {
  var t = Array(repeating: Array(repeating: ".", count: 16), count: 9)
  if kind == 1 || kind == 3 {
    for y in 0..<9 {
      for x in 0..<16 { if coast(Double(x), Double(y), kind) < 0 { t[y][x] = "~" } }
    }
  }
  for road in f.roads {
    for (a, b) in zip(road, road.dropFirst()) {
      precondition(a.0 == b.0 || a.1 == b.1)
      for y in min(a.1, b.1)...max(a.1, b.1) where (0..<9).contains(y) {
        for x in min(a.0, b.0)...max(a.0, b.0) where (0..<16).contains(x) {
          if t[y][x] == "~" { precondition(f.bridges.contains { $0 == (x, y) }) }
          t[y][x] = "="
        }
      }
    }
  }
  for (x, y) in f.bridges {
    precondition(
      t[y][x] == "=" && kind == 1 && coast(Double(x), Double(y), kind) < 0,
      "Bridge outside a crossing")
    t[y][x] = "+"
  }
  for (sym, objects) in [("F", f.trees), ("R", f.rocks)] {
    for (x, y) in objects {
      precondition(t[y][x] == ".", "Object outside playable ground")
      t[y][x] = sym
    }
  }
  let rows = t.map { $0.joined() }

  precondition(
    rows == f.rows, "Road/water mismatch in " + f.id + ". Expected\n" + rows.joined(separator: "\n")
  )
  print(f.id + " OK")
}
for (index, field) in fields.enumerated() { validate(field, index) }
if !CommandLine.arguments.contains("--check") {
  let out = CommandLine.arguments.contains("--in-place") ? "." : "rendered"
  try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
  for (i, f) in fields.enumerated() {
    seed = UInt64(1724 + i)
    let ctx = context(W, H)
    ground(ctx, i)
    lakeDetails(ctx, i)
    roads(ctx, f, i)
    scenery(ctx, f)
    save(ctx, out + "/" + f.id + ".png")
    draw(preview, ctx.makeImage()!, Double((i % 2) * 968 + 8), Double((i / 2) * 548 + 8), 960, 540)
  }
  save(preview, out + "/preview.jpg")
}
