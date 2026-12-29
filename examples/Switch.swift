import Cocoa

// The demo owns the switch. ScreenPoint only draws the annotations.
final class Board: NSView {
  override var isFlipped: Bool { true }
  var on = true
  let toggle = CGRect(x: 134, y: 178, width: 102, height: 48)

  override func mouseDown(with event: NSEvent) {
    if toggle.contains(convert(event.locationInWindow, from: nil)) {
      on.toggle()
      needsDisplay = true
    }
  }

  override func draw(_ dirtyRect: NSRect) {
    func fill(_ frame: CGRect, _ radius: CGFloat, _ hex: Int) {
      rgb(hex).setFill()
      NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius).fill()
    }
    func caption(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, color: Int) {
      let label = NSAttributedString(
        string: text,
        attributes: [
          .font: NSFont.monospacedSystemFont(ofSize: size, weight: .semibold),
          .foregroundColor: rgb(color),
        ])
      label.draw(at: CGPoint(x: x - label.size().width / 2, y: y))
    }
    fill(bounds, 0, 0x101A2A)
    if let ctx = NSGraphicsContext.current?.cgContext {
      ctx.setFillColor(cgRGB(0x28364B))
      var dots = [CGRect]()
      dots.reserveCapacity(680)
      for x in stride(from: 12, to: 780, by: 20) {
        for y in stride(from: 42, to: 380, by: 20) {
          dots.append(CGRect(x: x, y: y, width: 2, height: 2))
        }
      }
      ctx.fill(dots)
    }
    fill(CGRect(x: 0, y: 0, width: 780, height: 34), 0, 0x1E2B40)
    caption("ScreenPoint  /  Switch demo", x: 390, y: 9, size: 13, color: 0xC7D6EE)
    let signal = on ? 0x58ECC2 : 0x465771
    fill(CGRect(x: 220, y: 200, width: 370, height: 4), 2, signal)
    for x in [305, 390, 475] {
      fill(CGRect(x: x - 6, y: 196, width: 12, height: 12), 6, signal)
    }
    fill(toggle, 24, on ? 0x4785F5 : 0x465771)
    fill(CGRect(x: on ? 192 : 138, y: 182, width: 40, height: 40), 20, 0xFFFFFF)
    caption(on ? "ON" : "OFF", x: on ? 164 : 205, y: 193, size: 15, color: 0xFFFFFF)
    caption("SW1", x: 185, y: 249, size: 14, color: 0xADC0DB)
    if on {
      NSGradient(
        starting: rgb(signal).withAlphaComponent(0.4), ending: rgb(signal).withAlphaComponent(0))?
        .draw(
          in: NSBezierPath(ovalIn: CGRect(x: 512, y: 117, width: 170, height: 170)),
          relativeCenterPosition: .zero)
    }
    fill(CGRect(x: 563, y: 168, width: 68, height: 68), 34, 0x0B1221)
    fill(CGRect(x: 569, y: 174, width: 56, height: 56), 28, signal)
    fill(CGRect(x: 580, y: 182, width: 16, height: 12), 6, on ? 0xC1FFF1 : 0x586C84)
    caption("D1", x: 597, y: 124, size: 14, color: 0xADC0DB)
  }
}

@main
struct Demo {
  static func main() throws {
    let board = Board(frame: CGRect(x: 0, y: 0, width: 780, height: 380))
    let data = try Data(contentsOf: URL(fileURLWithPath: "examples/switch.json"))
    if CommandLine.arguments.count == 2 {
      // Render a synthetic example without reading any desktop pixels.
      let marks = try JSONDecoder().decode([Mark].self, from: data)
      let png = renderPNG(size: board.bounds.size) { ctx in
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        board.draw(board.bounds)
        NSGraphicsContext.restoreGraphicsState()
        paint(marks, in: board.bounds, context: ctx)
      }!
      try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .withoutOverwriting)
      return
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let window = NSWindow(
      contentRect: board.bounds, styleMask: [.titled, .closable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.title = "ScreenPoint demo"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.contentView = board
    window.center()
    window.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    let observer = NotificationCenter.default.addObserver(
      forName: NSWindow.willCloseNotification, object: window, queue: .main
    ) { _ in app.terminate(nil) }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
      let task = Process()
      task.executableURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        ".local/bin/screenpoint")
      task.arguments = ["show", "#\(window.windowNumber)", "780", "380", "120"]
      let pipe = Pipe()
      task.standardInput = pipe
      do {
        try task.run()
        pipe.fileHandleForWriting.write(data)
        pipe.fileHandleForWriting.closeFile()
      } catch {
        print(error)
        app.terminate(nil)
      }
    }
    withExtendedLifetime((observer, window)) { app.run() }
  }
}
