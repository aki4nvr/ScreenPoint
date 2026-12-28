import Cocoa

struct Mark: Codable {
  let kind: String
  var rect: [CGFloat]?
  var points: [CGFloat]?
  var at: [CGFloat]?
  var label: String?
  var color: String?
  var valid: Bool {
    let path = points ?? []
    guard (label?.count ?? 0) <= 120, at == nil || at?.count == 2,
      (path + (rect ?? []) + (at ?? [])).allSatisfy({ $0.isFinite && abs($0) < 100000 })
    else { return false }
    switch kind {
    case "box", "oval": return rect?.count == 4 && rect![2] > 0 && rect![3] > 0
    case "arrow", "pen", "line": return path.count >= 4 && path.count <= 4000 && path.count % 2 == 0
    case "text": return at != nil && !(label ?? "").isEmpty
    default: return false
    }
  }
}
struct Scene: Codable {
  let id: String, pid: Int, window: Int, width: Int, height: Int
  let sourceW: CGFloat, sourceH: CGFloat, seconds: Double
  let marks: [Mark]
}
func rgb(_ hex: Int) -> NSColor {
  NSColor(
    srgbRed: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
    blue: Double(hex & 255) / 255, alpha: 1)
}
let inks = [
  "gold": 0xFFCA56, "mint": 0x52F5CE, "blue": 0x82CFFF, "pink": 0xFF85B5, "red": 0xFF7761,
  "white": 0xFFFFFF,
]
let dark = rgb(0x101927)
func stroke(_ path: NSBezierPath, _ color: NSColor, _ w: CGFloat = 3.0) {
  path.lineCapStyle = .round
  path.lineJoinStyle = .round
  dark.withAlphaComponent(0.78).setStroke()
  path.lineWidth = w + 2.3
  path.stroke()
  color.setStroke()
  path.lineWidth = w
  path.stroke()
}
func arrow(_ start: CGPoint, _ end: CGPoint, _ color: NSColor) {
  let a = atan2(end.y - start.y, end.x - start.x)
  let length = min(11, hypot(end.y - start.y, end.x - start.x) * 0.4)
  let p = NSBezierPath()
  p.move(to: start)
  p.line(to: end)
  for t in [a + 0.51, a - 0.51] {
    p.move(to: end)
    p.line(to: CGPoint(x: end.x - cos(t) * length, y: end.y - sin(t) * length))
  }
  stroke(p, color, 2.6)
}
func edge(_ box: CGRect, toward p: CGPoint, gap: CGFloat) -> CGPoint {
  let x = p.x - box.midX
  let y = p.y - box.midY
  let factor = max(0.001, max(abs(x) / (box.width / 2 + gap), abs(y) / (box.height / 2 + gap)))
  return CGPoint(x: box.midX + x / factor, y: box.midY + y / factor)
}
func paint(_ scene: Scene, in bounds: CGRect) {
  let sx = bounds.width / scene.sourceW
  let sy = bounds.height / scene.sourceH
  var taken = [CGRect]()
  let palette = ["gold", "mint", "blue", "pink"]
  for (i, m) in scene.marks.enumerated() {
    let color = rgb(inks[m.color ?? palette[i % palette.count]] ?? 0xFFCA56)
    var target: CGRect?
    if let r = m.rect, r.count == 4 {
      let b = CGRect(x: r[0] * sx, y: r[1] * sy, width: r[2] * sx, height: r[3] * sy)
      let path =
        m.kind == "oval"
        ? NSBezierPath(ovalIn: b) : NSBezierPath(roundedRect: b, xRadius: 10, yRadius: 10)
      color.withAlphaComponent(0.06).setFill()
      path.fill()
      stroke(path, color)
      target = b
    }
    if let pts = m.points, pts.count >= 4, pts.count % 2 == 0 {
      let points = stride(from: 0, to: pts.count, by: 2).map {
        CGPoint(x: pts[$0] * sx, y: pts[$0 + 1] * sy)
      }
      if m.kind == "arrow" {
        arrow(points[0], points.last!, color)
      } else {
        let line = NSBezierPath()
        line.move(to: points[0])
        for p in points.dropFirst() { line.line(to: p) }
        stroke(line, color, m.kind == "pen" ? 3.6 : 2.7)
      }
    }
    guard let label = m.label, !label.isEmpty else { continue }
    let title = label.components(separatedBy: "\n")
    let text = NSMutableAttributedString(
      string: title[0],
      attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .bold), .foregroundColor: color])
    if title.count > 1 {
      text.append(
        NSAttributedString(
          string: "\n" + title.dropFirst().joined(separator: "\n"),
          attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white,
          ]))
    }
    let opts: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
    let measure = text.boundingRect(
      with: CGSize(width: min(340, max(40, bounds.width - 48)), height: 600), options: opts)
    let w = ceil(measure.width) + 30
    let h = ceil(measure.height) + 19
    let b = target ?? .zero
    let candidates = [
      CGPoint(x: b.maxX + 38, y: b.midY - h / 2), CGPoint(x: b.minX - w - 38, y: b.midY - h / 2),
      CGPoint(x: b.midX - w / 2, y: b.maxY + 31), CGPoint(x: b.midX - w / 2, y: b.minY - h - 31),
    ]
    var pos =
      candidates.first { p in
        let box = CGRect(origin: p, size: CGSize(width: w, height: h))
        return bounds.insetBy(dx: 6, dy: 6).contains(box)
          && !taken.contains(where: { $0.intersects(box) })
      } ?? candidates[2]
    if let a = m.at, a.count == 2 { pos = CGPoint(x: a[0] * sx, y: a[1] * sy) }
    let box = CGRect(
      x: max(6, min(pos.x, bounds.width - w - 6)), y: max(6, min(pos.y, bounds.height - h - 6)),
      width: w, height: h)
    taken.append(box.insetBy(dx: -5, dy: -5))
    if target != nil && !box.insetBy(dx: -10, dy: -10).intersects(b) {
      arrow(
        edge(box, toward: CGPoint(x: b.midX, y: b.midY), gap: 0),
        edge(b, toward: CGPoint(x: box.midX, y: box.midY), gap: 6), color)
    }
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
    shadow.shadowBlurRadius = 7
    shadow.shadowOffset = NSSize(width: 0, height: -2)
    shadow.set()
    let bubble = NSBezierPath(roundedRect: box, xRadius: 11, yRadius: 11)
    dark.withAlphaComponent(0.97).setFill()
    bubble.fill()
    NSGraphicsContext.restoreGraphicsState()
    color.withAlphaComponent(0.88).setStroke()
    bubble.lineWidth = 1.4
    bubble.stroke()
    text.draw(with: box.insetBy(dx: 14, dy: 8), options: opts)
  }
}

final class Canvas: NSView {
  var scene: Scene!
  var holes = [CGRect]()
  override var isFlipped: Bool { true }
  override var isOpaque: Bool { false }
  override func draw(_ dirtyRect: NSRect) {
    guard let ctx = NSGraphicsContext.current?.cgContext, let scene else { return }
    ctx.clear(dirtyRect)
    ctx.saveGState()
    for hole in holes {
      ctx.beginPath()
      ctx.addRect(bounds)
      ctx.addRect(hole)
      ctx.clip(using: .evenOdd)
    }
    paint(scene, in: bounds)
    ctx.restoreGState()
  }
}
