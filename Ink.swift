import Cocoa
import CoreText
import ImageIO

@inline(__always)
private func finiteAndBounded(_ values: [CGFloat]?) -> Bool {
  guard let values else { return true }
  for v in values {
    if !v.isFinite || abs(v) >= 100000 { return false }
  }
  return true
}

struct Mark: Codable, Equatable {
  let kind: String
  var rect: [CGFloat]?
  var points: [CGFloat]?
  var at: [CGFloat]?
  var label: String?
  var color: String?
  var valid: Bool {
    guard (label?.count ?? 0) <= 120, at == nil || at?.count == 2,
      finiteAndBounded(points), finiteAndBounded(rect), finiteAndBounded(at)
    else { return false }
    switch kind {
    case "box", "oval":
      guard let r = rect else { return false }
      return r.count == 4 && r[2] > 0 && r[3] > 0
    case "arrow", "pen", "line":
      guard let p = points else { return false }
      return p.count >= 4 && p.count <= 4000 && p.count.isMultiple(of: 2)
    case "text": return at != nil && !(label ?? "").isEmpty
    default: return false
    }
  }
}

// The image can also contain a sharing badge, padding or a sheet's parent.
// All coordinates in a command use the original image, including label positions.
struct WindowMapping {
  let pixels: CGRect

  init?(width: CGFloat, height: CGFloat, windowRect: [CGFloat]? = nil) {
    guard width >= 1, height >= 1, width < 40000, height < 40000 else { return nil }
    let image = CGRect(x: 0, y: 0, width: width, height: height)
    if let r = windowRect {
      guard r.count == 4, r.allSatisfy(\.isFinite), r[2] >= 1, r[3] >= 1 else { return nil }
      pixels = CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
      guard image.contains(pixels) else { return nil }
    } else {
      pixels = image
    }
  }

  func matches(_ size: CGSize) -> Bool {
    abs((size.width / size.height) / (pixels.width / pixels.height) - 1) < 0.012
  }

  func project(_ mark: Mark, into size: CGSize) -> Mark? {
    guard mark.valid else { return nil }
    let sx = size.width / pixels.width
    let sy = size.height / pixels.height
    let minX = pixels.minX
    let minY = pixels.minY
    @inline(__always) func ok(_ v: CGFloat) -> Bool { v.isFinite && abs(v) < 100000 }
    var result = mark
    if let r = mark.rect, r.count == 4 {
      let nx = (r[0] - minX) * sx
      let ny = (r[1] - minY) * sy
      let nw = r[2] * sx
      let nh = r[3] * sy
      guard ok(nx), ok(ny), ok(nw), ok(nh), nw > 0, nh > 0 else { return nil }
      result.rect = [nx, ny, nw, nh]
    }
    if let pts = mark.points {
      var out = [CGFloat]()
      out.reserveCapacity(pts.count)
      var i = 0
      while i + 1 < pts.count {
        let nx = (pts[i] - minX) * sx
        let ny = (pts[i + 1] - minY) * sy
        guard ok(nx), ok(ny) else { return nil }
        out.append(nx)
        out.append(ny)
        i += 2
      }
      result.points = out
    }
    if let at = mark.at {
      let nx = (at[0] - minX) * sx
      let ny = (at[1] - minY) * sy
      guard ok(nx), ok(ny) else { return nil }
      result.at = [nx, ny]
    }
    // A ring can extend beyond the edge, but its target must be inside.
    if let target = result.targetPoint,
      !(0...size.width).contains(target.x) || !(0...size.height).contains(target.y)
    {
      return nil
    }
    return result
  }
}

extension Mark {
  var targetPoint: CGPoint? {
    switch kind {
    case "oval", "box":
      guard let r = rect, r.count == 4 else { return nil }
      return CGPoint(x: r[0] + r[2] / 2, y: r[1] + r[3] / 2)
    case "arrow":
      guard let p = points, p.count >= 4 else { return nil }
      return CGPoint(x: p[p.count - 2], y: p[p.count - 1])
    case "text":
      guard let a = at, a.count == 2 else { return nil }
      return CGPoint(x: a[0], y: a[1])
    default: return nil
    }
  }
}

// CLI input is projected once. The scene, canvas and occlusion rectangles
// all use top-left window-local points, independent of display backing scale.
struct Scene: Codable {
  let id: String, pid: Int, window: Int, width: Int, height: Int
  let seconds: Double
  let marks: [Mark]
  var follow: Bool?

  func visibleMarks(behind holes: [CGRect]) -> [Mark] {
    if holes.isEmpty { return marks }
    return marks.filter { mark in
      guard let target = mark.targetPoint else { return true }
      return !holes.contains { $0.contains(target) }
    }
  }
}

let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

func rgb(_ hex: Int) -> NSColor {
  NSColor(
    srgbRed: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
    blue: Double(hex & 255) / 255, alpha: 1)
}

func cgRGB(_ hex: Int, alpha: CGFloat = 1) -> CGColor {
  CGColor(
    colorSpace: srgbSpace,
    components: [
      CGFloat((hex >> 16) & 255) / 255,
      CGFloat((hex >> 8) & 255) / 255,
      CGFloat(hex & 255) / 255,
      alpha,
    ])!
}

let inks = [
  "gold": 0xFFCA56, "mint": 0x52F5CE, "blue": 0x82CFFF, "pink": 0xFF85B5, "red": 0xFF7761,
  "white": 0xFFFFFF,
]
let dark = rgb(0x101927)
private let darkStrokeCG = cgRGB(0x101927, alpha: 0.78)
private let darkBubbleCG = cgRGB(0x101927, alpha: 0.97)
private let whiteCG = cgRGB(0xFFFFFF, alpha: 1)
private let titleFont: CTFont = NSFont.systemFont(ofSize: 15, weight: .bold)
private let bodyFont: CTFont = NSFont.systemFont(ofSize: 13, weight: .medium)
private let shadowStrokes: [(width: CGFloat, color: CGColor)] = [
  (10.0, cgRGB(0x000000, alpha: 0.055)),
  (3.8, cgRGB(0x000000, alpha: 0.13)),
]

private struct InkStyle {
  let stroke: CGColor
  let fill: CGColor
  let border: CGColor
  let titleAttrs: [NSAttributedString.Key: Any]

  init(_ hex: Int) {
    stroke = cgRGB(hex, alpha: 1)
    fill = cgRGB(hex, alpha: 0.06)
    border = cgRGB(hex, alpha: 0.88)
    titleAttrs = [
      NSAttributedString.Key(kCTFontAttributeName as String): titleFont,
      NSAttributedString.Key(kCTForegroundColorAttributeName as String): stroke,
    ]
  }
}

private let bodyAttrs: [NSAttributedString.Key: Any] = [
  NSAttributedString.Key(kCTFontAttributeName as String): bodyFont,
  NSAttributedString.Key(kCTForegroundColorAttributeName as String): whiteCG,
]
private let defaultStyle = InkStyle(0xFFCA56)
private let stylesByName: [String: InkStyle] = inks.mapValues { InkStyle($0) }
private let paletteStyles: [InkStyle] = ["gold", "mint", "blue", "pink"].map {
  stylesByName[$0] ?? defaultStyle
}

private func arrowPath(_ start: CGPoint, _ end: CGPoint) -> CGPath {
  let dx = end.x - start.x
  let dy = end.y - start.y
  let a = atan2(dy, dx)
  let length = min(11, hypot(dy, dx) * 0.4)
  let p = CGMutablePath()
  p.move(to: start)
  p.addLine(to: end)
  let a1 = a + 0.51
  let a2 = a - 0.51
  p.move(to: end)
  p.addLine(to: CGPoint(x: end.x - cos(a1) * length, y: end.y - sin(a1) * length))
  p.move(to: end)
  p.addLine(to: CGPoint(x: end.x - cos(a2) * length, y: end.y - sin(a2) * length))
  return p
}

func edge(_ box: CGRect, toward p: CGPoint, gap: CGFloat, oval: Bool = false) -> CGPoint {
  let x = p.x - box.midX
  let y = p.y - box.midY
  let dx = abs(x) / (box.width / 2 + gap)
  let dy = abs(y) / (box.height / 2 + gap)
  let factor = max(0.001, oval ? hypot(dx, dy) : max(dx, dy))
  return CGPoint(x: box.midX + x / factor, y: box.midY + y / factor)
}

@inline(__always)
private func strokeCG(_ ctx: CGContext, _ path: CGPath, _ color: CGColor, _ w: CGFloat = 3.0) {
  ctx.setStrokeColor(darkStrokeCG)
  ctx.setLineWidth(w + 2.3)
  ctx.addPath(path)
  ctx.strokePath()
  ctx.setStrokeColor(color)
  ctx.setLineWidth(w)
  ctx.addPath(path)
  ctx.strokePath()
}

private enum PreparedText {
  case lines([(line: CTLine, baselineOffset: CGFloat)])
  case frame(CTFrame)
}

private struct PreparedLabel {
  let box: CGRect
  let bubblePath: CGPath
  let textRect: CGRect
  let text: PreparedText
  let leader: CGPath?
}

private struct PreparedMark {
  let style: InkStyle
  let shapePath: CGPath?
  let linePath: CGPath?
  let lineWidth: CGFloat
  let label: PreparedLabel?
}

private struct PreparedScene {
  let items: [PreparedMark]
  let contentBounds: CGRect

  static func build(_ marks: [Mark], in bounds: CGRect) -> PreparedScene {
    var items = [PreparedMark]()
    items.reserveCapacity(marks.count)
    var taken = [CGRect]()
    taken.reserveCapacity(marks.count)
    let insetBounds = bounds.insetBy(dx: 6, dy: 6)
    let maxTextWidth = min(340, max(40, bounds.width - 48))
    var dirty = CGRect.null

    for (i, m) in marks.enumerated() {
      let style: InkStyle
      if let name = m.color {
        style = stylesByName[name] ?? defaultStyle
      } else {
        style = paletteStyles[i % paletteStyles.count]
      }

      var target: CGRect?
      var shapePath: CGPath?
      if let r = m.rect, r.count == 4 {
        let b = CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
        shapePath =
          m.kind == "oval"
          ? CGPath(ellipseIn: b, transform: nil)
          : CGPath(roundedRect: b, cornerWidth: min(10, b.width / 2),
                   cornerHeight: min(10, b.height / 2), transform: nil)
        dirty = dirty.union(b.insetBy(dx: -5, dy: -5))
        target = b
      }

      var linePath: CGPath?
      var lineWidth: CGFloat = 2.7
      if let pts = m.points, pts.count >= 4, pts.count.isMultiple(of: 2) {
        if m.kind == "arrow" {
          let p = arrowPath(
            CGPoint(x: pts[0], y: pts[1]),
            CGPoint(x: pts[pts.count - 2], y: pts[pts.count - 1]))
          linePath = p
          lineWidth = 2.6
          dirty = dirty.union(p.boundingBoxOfPath.insetBy(dx: -5, dy: -5))
        } else {
          let p = CGMutablePath()
          p.move(to: CGPoint(x: pts[0], y: pts[1]))
          var idx = 2
          while idx + 1 < pts.count {
            p.addLine(to: CGPoint(x: pts[idx], y: pts[idx + 1]))
            idx += 2
          }
          linePath = p
          lineWidth = m.kind == "pen" ? 3.6 : 2.7
          dirty = dirty.union(p.boundingBoxOfPath.insetBy(dx: -6, dy: -6))
        }
      }

      var preparedLabel: PreparedLabel?
      if let label = m.label, !label.isEmpty {
        let rawLines = label.split(separator: "\n", omittingEmptySubsequences: false)
        var fastLines = [(line: CTLine, baselineOffset: CGFloat)]()
        fastLines.reserveCapacity(rawLines.count)
        var maxW: CGFloat = 0
        var totalH: CGFloat = 0
        var fitsSingleLines = true
        for (lineIdx, sub) in rawLines.enumerated() {
          let attrs = lineIdx == 0 ? style.titleAttrs : bodyAttrs
          let ctLine = CTLineCreateWithAttributedString(
            NSAttributedString(string: String(sub), attributes: attrs))
          var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
          let lw = CGFloat(CTLineGetTypographicBounds(ctLine, &asc, &desc, &lead))
          if lw > maxTextWidth {
            fitsSingleLines = false
            break
          }
          if sub.isEmpty {
            let f = lineIdx == 0 ? titleFont : bodyFont
            asc = CTFontGetAscent(f)
            desc = CTFontGetDescent(f)
            lead = CTFontGetLeading(f)
          }
          fastLines.append((ctLine, totalH + asc))
          if lw > maxW { maxW = lw }
          totalH += asc + desc + lead + (lineIdx + 1 < rawLines.count ? 1.5 : 0)
        }

        let measureW: CGFloat
        let measureH: CGFloat
        var fallbackFramesetter: CTFramesetter?
        if fitsSingleLines {
          measureW = maxW
          measureH = totalH
        } else {
          let attr: NSAttributedString
          if let nl = label.firstIndex(of: "\n") {
            let mutable = NSMutableAttributedString(
              string: String(label[..<nl]), attributes: style.titleAttrs)
            mutable.append(NSAttributedString(string: String(label[nl...]), attributes: bodyAttrs))
            attr = mutable
          } else {
            attr = NSAttributedString(string: label, attributes: style.titleAttrs)
          }
          let fs = CTFramesetterCreateWithAttributedString(attr)
          let measure = CTFramesetterSuggestFrameSizeWithConstraints(
            fs, CFRange(), nil, CGSize(width: maxTextWidth, height: 600), nil)
          measureW = measure.width
          measureH = measure.height
          fallbackFramesetter = fs
        }

        let w = ceil(measureW) + 30
        let h = ceil(measureH) + 19
        let b = target ?? .zero
        var pos: CGPoint
        if let a = m.at, a.count == 2 {
          pos = CGPoint(x: a[0], y: a[1])
        } else {
          let c0 = CGPoint(x: b.maxX + 38, y: b.midY - h / 2)
          let c1 = CGPoint(x: b.minX - w - 38, y: b.midY - h / 2)
          let c2 = CGPoint(x: b.midX - w / 2, y: b.maxY + 31)
          let c3 = CGPoint(x: b.midX - w / 2, y: b.minY - h - 31)
          func fits(_ p: CGPoint) -> Bool {
            let candidate = CGRect(origin: p, size: CGSize(width: w, height: h))
            guard insetBounds.contains(candidate) else { return false }
            for t in taken where t.intersects(candidate) { return false }
            return true
          }
          if fits(c0) { pos = c0 }
          else if fits(c1) { pos = c1 }
          else if fits(c2) { pos = c2 }
          else if fits(c3) { pos = c3 }
          else { pos = c2 }
        }
        let box = CGRect(
          x: max(6, min(pos.x, bounds.width - w - 6)),
          y: max(6, min(pos.y, bounds.height - h - 6)),
          width: w, height: h)
        taken.append(box.insetBy(dx: -5, dy: -5))
        dirty = dirty.union(box.insetBy(dx: -8, dy: -10))
        var leader: CGPath?
        if target != nil && !box.insetBy(dx: -10, dy: -10).intersects(b) {
          let lp = arrowPath(
            edge(box, toward: CGPoint(x: b.midX, y: b.midY), gap: 0),
            edge(b, toward: CGPoint(x: box.midX, y: box.midY), gap: 6, oval: m.kind == "oval"))
          leader = lp
          dirty = dirty.union(lp.boundingBoxOfPath.insetBy(dx: -5, dy: -5))
        }
        let radius = min(11, min(box.width, box.height) / 2)
        let bubblePath = CGPath(
          roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
        let textRect = box.insetBy(dx: 14, dy: 8)
        let preparedText: PreparedText
        if let fs = fallbackFramesetter {
          let framePath = CGPath(
            rect: CGRect(
              x: 0, y: 0, width: max(1, textRect.width + 2), height: max(1, textRect.height + 4)),
            transform: nil)
          preparedText = .frame(CTFramesetterCreateFrame(fs, CFRange(), framePath, nil))
        } else {
          preparedText = .lines(fastLines)
        }
        preparedLabel = PreparedLabel(
          box: box, bubblePath: bubblePath,
          textRect: textRect, text: preparedText, leader: leader)
      }

      items.append(PreparedMark(
        style: style, shapePath: shapePath, linePath: linePath,
        lineWidth: lineWidth, label: preparedLabel))
    }
    let clipped = dirty.isNull ? .zero : dirty.intersection(bounds).integral
    return PreparedScene(items: items, contentBounds: clipped)
  }

  func draw(in ctx: CGContext) {
    ctx.saveGState()
    ctx.setFlatness(1.0)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    for item in items {
      let style = item.style
      if let shape = item.shapePath {
        ctx.setFillColor(style.fill)
        ctx.addPath(shape)
        ctx.fillPath()
        strokeCG(ctx, shape, style.stroke, 3.0)
      }
      if let line = item.linePath {
        strokeCG(ctx, line, style.stroke, item.lineWidth)
      }
      if let label = item.label {
        if let leader = label.leader {
          strokeCG(ctx, leader, style.stroke, 2.6)
        }
        ctx.translateBy(x: 0, y: 2)
        for s in shadowStrokes {
          ctx.setStrokeColor(s.color)
          ctx.setLineWidth(s.width)
          ctx.addPath(label.bubblePath)
          ctx.strokePath()
        }
        ctx.translateBy(x: 0, y: -2)
        ctx.setFillColor(darkBubbleCG)
        ctx.addPath(label.bubblePath)
        ctx.fillPath()
        ctx.setStrokeColor(style.border)
        ctx.setLineWidth(1.4)
        ctx.addPath(label.bubblePath)
        ctx.strokePath()
        switch label.text {
        case .lines(let lines):
          ctx.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
          for entry in lines {
            ctx.textPosition = CGPoint(
              x: label.textRect.minX, y: label.textRect.minY + entry.baselineOffset)
            CTLineDraw(entry.line, ctx)
          }
        case .frame(let ctFrame):
          ctx.saveGState()
          ctx.textMatrix = .identity
          ctx.translateBy(x: label.textRect.minX, y: label.textRect.maxY + 4)
          ctx.scaleBy(x: 1, y: -1)
          CTFrameDraw(ctFrame, ctx)
          ctx.restoreGState()
        }
      }
    }
    ctx.restoreGState()
  }
}

func paint(_ marks: [Mark], in bounds: CGRect, context ctx: CGContext) {
  PreparedScene.build(marks, in: bounds).draw(in: ctx)
}

func paint(_ marks: [Mark], in bounds: CGRect) {
  guard let ctx = NSGraphicsContext.current?.cgContext else { return }
  paint(marks, in: bounds, context: ctx)
}

func mainDisplayScale() -> CGFloat {
  guard let mode = CGDisplayCopyDisplayMode(CGMainDisplayID()), mode.width > 0 else { return 2 }
  return max(1, CGFloat(mode.pixelWidth) / CGFloat(mode.width))
}

func renderPNG(size: CGSize, scale: CGFloat = mainDisplayScale(), _ draw: (CGContext) -> Void)
  -> Data?
{
  let pw = max(1, Int((size.width * scale).rounded()))
  let ph = max(1, Int((size.height * scale).rounded()))
  guard
    let ctx = CGContext(
      data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
      space: srgbSpace,
      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
        | CGBitmapInfo.byteOrder32Little.rawValue)
  else { return nil }
  ctx.translateBy(x: 0, y: CGFloat(ph))
  ctx.scaleBy(x: scale, y: -scale)
  draw(ctx)
  guard let image = ctx.makeImage() else { return nil }
  let data = NSMutableData()
  guard let dest = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else {
    return nil
  }
  CGImageDestinationAddImage(dest, image, nil)
  guard CGImageDestinationFinalize(dest) else { return nil }
  return data as Data
}

final class Canvas: NSView {
  var marks = [Mark]() {
    didSet {
      if marks != oldValue { invalidateCache() }
    }
  }
  var holes = [CGRect]()
  private var prepared: PreparedScene?
  private var preparedSize: CGSize = .zero
  private var drawCount = 0
  private var cachedImage: CGImage?
  private var cachedRect: CGRect = .zero
  private var cachedScale: CGFloat = 0
  override var isFlipped: Bool { true }
  override var isOpaque: Bool { false }

  private func invalidateCache() {
    prepared = nil
    cachedImage = nil
    cachedRect = .zero
    cachedScale = 0
    drawCount = 0
  }

  private func rasterizeCache(_ scene: PreparedScene, scale: CGFloat, matching ctx: CGContext) {
    let rect = scene.contentBounds
    guard !rect.isEmpty else {
      cachedImage = nil
      cachedRect = .zero
      cachedScale = scale
      return
    }
    let pw = max(1, Int((rect.width * scale).rounded()))
    let ph = max(1, Int((rect.height * scale).rounded()))
    let colorSpace = ctx.colorSpace ?? srgbSpace
    let defaultInfo =
      CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    let bitmapInfo = ctx.bitmapInfo.rawValue != 0 ? ctx.bitmapInfo.rawValue : defaultInfo
    guard
      let off = CGContext(
        data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: bitmapInfo)
        ?? CGContext(
          data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0,
          space: srgbSpace, bitmapInfo: defaultInfo)
    else { return }
    // Render without vertical flip so CGContext.draw in flipped Canvas lands right-side-up.
    off.scaleBy(x: scale, y: scale)
    off.translateBy(x: -rect.minX, y: -rect.minY)
    scene.draw(in: off)
    cachedImage = off.makeImage()
    cachedRect = rect
    cachedScale = scale
  }

  override func draw(_ dirtyRect: NSRect) {
    guard let ctx = NSGraphicsContext.current?.cgContext else { return }
    ctx.clear(dirtyRect)
    if prepared == nil || preparedSize != bounds.size {
      invalidateCache()
      prepared = PreparedScene.build(marks, in: bounds)
      preparedSize = bounds.size
    }
    guard let prepared else { return }
    drawCount += 1
    let scale = max(1, abs(ctx.userSpaceToDeviceSpaceTransform.a))
    if drawCount >= 2 && (cachedImage == nil || cachedScale != scale) {
      rasterizeCache(prepared, scale: scale, matching: ctx)
    }
    let hasHoles = !holes.isEmpty
    if hasHoles {
      ctx.saveGState()
      for hole in holes {
        ctx.beginPath()
        ctx.addRect(bounds)
        ctx.addRect(hole)
        ctx.clip(using: .evenOdd)
      }
    }
    if let img = cachedImage, !cachedRect.isEmpty {
      ctx.saveGState()
      ctx.interpolationQuality = .none
      ctx.draw(img, in: cachedRect)
      ctx.restoreGState()
    } else {
      prepared.draw(in: ctx)
    }
    if hasHoles { ctx.restoreGState() }
  }
}
