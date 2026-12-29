import Cocoa

// A real AppKit popup, controlled by this fixture. No input events or screenshots.
@main
struct FollowMenu {
  static func main() {
    if CommandLine.arguments.count == 4 {
      // Verify the actual overlay is above the menu at the same window bounds.
      let pid = Int(CommandLine.arguments[2])!
      let menuID = Int(CommandLine.arguments[3])!
      // Wait for WindowServer to present the exact bounds. A popup may also
      // be dismissed externally while the test is running.
      for _ in 0..<40 {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
          kCGNullWindowID) as? [[String: Any]],
          let menu = list.first(where: { $0[kCGWindowNumber as String] as? Int == menuID }),
          let level = menu[kCGWindowLayer as String] as? Int,
          let bounds = menu[kCGWindowBounds as String] as? [String: CGFloat]
        else { print("Test menu closed before overlay verification"); exit(1) }
        let above = list.prefix { $0[kCGWindowNumber as String] as? Int != menuID }
        if above.contains(where: {
          $0[kCGWindowOwnerPID as String] as? Int == pid &&
          $0[kCGWindowLayer as String] as? Int == level + 1 &&
          $0[kCGWindowBounds as String] as? [String: CGFloat] == bounds
        }) { return }
        usleep(25_000)
      }
      print("No matching overlay above menu")
      exit(1)
    }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let dir = URL(fileURLWithPath: CommandLine.arguments[1])
    nonisolated func signal(_ name: String) -> Bool {
      FileManager.default.fileExists(atPath: dir.appendingPathComponent(name).path)
    }
    if CommandLine.arguments.last == "cover" {
      // From another process, cover the mark's center but leave its label exposed.
      let panel = NSPanel(
        contentRect: CGRect(x: 310, y: 290, width: 120, height: 72),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      panel.level = .floating
      panel.hidesOnDeactivate = false
      panel.animationBehavior = .none
      panel.orderFrontRegardless()
      let end = Date().addingTimeInterval(8)
      while !signal("uncover") && !signal("stop") && Date() < end {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
      }
      panel.orderOut(nil)
      return
    }
    let window = NSWindow(
      contentRect: CGRect(x: 240, y: 140, width: 420, height: 300),
      styleMask: [.borderless], backing: .buffered, defer: false)
    window.animationBehavior = .none
    window.orderFrontRegardless()
    let menu = NSMenu()
    menu.addItem(withTitle: "ScreenPoint Test", action: nil, keyEquivalent: "")
    menu.addItem(withTitle: "Next step", action: nil, keyEquivalent: "")
    try! String(window.windowNumber).write(
      to: dir.appendingPathComponent("window"), atomically: true, encoding: .utf8)
    let end = Date().addingTimeInterval(20)
    var opened = false
    let t = Timer(timeInterval: 0.1, repeats: true) { _ in
      if Date() > end || signal("stop") {
        menu.cancelTracking()
        app.terminate(nil)
      } else if signal("close") {
        menu.cancelTracking()
      } else if !opened && signal("open") {
        opened = true
        DispatchQueue.main.async {
          menu.popUp(positioning: nil, at: NSPoint(x: 140, y: 160), in: window.contentView)
        }
      }
    }
    RunLoop.main.add(t, forMode: .common)
    app.run()
  }
}
