import Cocoa
import Darwin

let fm = FileManager.default
let root = fm.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Caches/local.screenpoint.guide")
let inbox = root.appendingPathComponent("scene.json")
let report = root.appendingPathComponent("status.json")
let bundle = "local.screenpoint.guide"
// A shell can pass just "screenpoint" as argv[0]. Use the installed app for
// PATH and symlink launches, and the enclosing bundle for direct invocations.
let agent = Bundle.main.bundleIdentifier == bundle
  ? Bundle.main.bundleURL
  : fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications/ScreenPoint.app")
func fail(_ msg: String) -> Never {
  FileHandle.standardError.write(Data((msg + "\n").utf8))
  exit(1)
}
func save(_ data: Data, to file: URL) throws {
  try data.write(to: file, options: [.atomic])
}
struct Receipt: Codable {
  let id: String, state: String, count: Int, frame: [Int], clippedAreas: Int, process: Int,
    passthrough: Bool
}
func current() -> Receipt? {
  guard let data = try? Data(contentsOf: report),
    let r = try? JSONDecoder().decode(Receipt.self, from: data),
    NSRunningApplication(processIdentifier: pid_t(r.process))?.bundleIdentifier == bundle
  else { return nil }
  return r
}
func output(_ r: Receipt) { print(String(decoding: try! JSONEncoder().encode(r), as: UTF8.self)) }
class Overlay: NSObject, NSApplicationDelegate {
  var panel: NSPanel!, status: NSStatusItem!, view = Canvas()
  var scene: Scene?, timeLeft = 0.0, deadline = Date.distantPast, last = Date(), showed = false
  var since = Date()
  var state = "", frame: [Int] = [], count = -1
  var changed: Date?
  var timer: Timer?
  func applicationDidFinishLaunching(_ notice: Notification) {
    panel = NSPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.title = "ScreenPoint"
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    panel.level = .floating
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary, .transient,
    ]
    panel.isReleasedWhenClosed = false
    panel.contentView = view
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    status.button?.image = NSImage(systemSymbolName: "scope", accessibilityDescription: "结束屏幕标注")
    status.button?.target = self
    status.button?.action = #selector(closeGuide)
    status.button?.toolTip = "ScreenPoint · 点此清除标注并退出"
    tick()
    let t = Timer(timeInterval: 0.16, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(t, forMode: .common)
    timer = t
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(closeGuide), name: NSWorkspace.willSleepNotification, object: nil)
  }
  @objc func closeGuide() {
    timer?.invalidate()
    panel.orderOut(nil)
    if let data = try? Data(contentsOf: inbox),
      let saved = try? JSONDecoder().decode(Scene.self, from: data), saved.id == scene?.id
    {
      try? fm.removeItem(at: inbox)
    }
    try? fm.removeItem(at: report)
    NSApp.terminate(nil)
  }
  func update(_ s: String, _ f: [Int] = [], _ n: Int = 0) {
    if s == state && f == frame && n == count { return }
    state = s
    frame = f
    count = n
    let r = Receipt(
      id: scene?.id ?? "", state: s, count: scene?.marks.count ?? 0, frame: f, clippedAreas: n,
      process: Int(getpid()), passthrough: panel.ignoresMouseEvents)
    if let data = try? JSONEncoder().encode(r) { try? save(data, to: report) }
  }
  func hide(_ status: String) {
    if panel.isVisible { panel.orderOut(nil) }
    showed = false
    update(status)
  }
  func tick() {
    let now = Date()
    let elapsed = now.timeIntervalSince(last)
    last = now
    guard
      let m = (try? inbox.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate
    else {
      closeGuide()
      return
    }
    if m != changed {
      guard let data = try? Data(contentsOf: inbox),
        let next = try? JSONDecoder().decode(Scene.self, from: data),
        next.marks.allSatisfy({ $0.valid }), next.sourceW > 0, next.sourceH > 0
      else {
        closeGuide()
        return
      }
      if changed == nil && now.timeIntervalSince(m) > 15 {
        closeGuide()
        return
      }
      scene = next
      view.scene = next
      changed = m
      timeLeft = next.seconds
      deadline = now.addingTimeInterval(max(600, next.seconds * 2))
      showed = false
      state = ""
      view.needsDisplay = true
    }
    guard let scene else { return }
    if showed { timeLeft -= elapsed }
    if timeLeft <= 0 || now > deadline {
      closeGuide()
      return
    }
    let list = Target.visible()
    guard let idx = list.firstIndex(where: { $0.id == scene.window && $0.pid == scene.pid }) else {
      if NSRunningApplication(processIdentifier: pid_t(scene.pid)) == nil {
        closeGuide()
        return
      }
      hide("window-hidden")
      return
    }
    let w = list[idx]
    guard w.width == scene.width && w.height == scene.height else {
      hide("resized-recapture")
      return
    }
    let rect = w.rect
    var holes = [CGRect]()
    for front in list.prefix(idx) {
      let overlap = rect.intersection(front.rect)
      if overlap.isNull || overlap.isEmpty { continue }
      if overlap == rect {
        hide("covered")
        return
      }
      holes.append(overlap.offsetBy(dx: -rect.minX, dy: -rect.minY))
    }
    let height = NSScreen.screens.first?.frame.maxY ?? 0
    let dest = CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    if panel.frame != dest {
      panel.setFrame(dest, display: false)
      view.needsDisplay = true
    }
    if view.holes != holes {
      view.holes = holes
      view.needsDisplay = true
    }
    if !showed || !panel.isVisible {
      panel.orderFrontRegardless()
      showed = true
    }
    if view.needsDisplay { view.displayIfNeeded() }
    update("shown", [Int(rect.minX), Int(rect.minY), w.width, w.height], holes.count)
  }
}
let argv = Array(CommandLine.arguments.dropFirst())
let cmd = argv.first ?? "help"
let help = """
  screenpoint windows 'KiCad'
  screenpoint show 'KiCad' 1882 1292 [seconds] < marks.json
  screenpoint show '#1234' 1882 1292 120 < marks.json
  screenpoint preview 'KiCad' 1882 1292 /tmp/practice.png < marks.json
  screenpoint status
  screenpoint clear
  """
umask(0o077)
try fm.createDirectory(
  at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
if cmd == "--serve" {
  let app = NSApplication.shared
  let delegate = Overlay()
  app.setActivationPolicy(.accessory)
  app.delegate = delegate
  withExtendedLifetime(delegate) { app.run() }
  exit(0)
}
if cmd == "clear" {
  try? fm.removeItem(at: inbox)
  for _ in 0..<30 {
    if current() == nil { break }
    usleep(40000)
  }
  if current() != nil { fail("clear not confirmed") }
  print("cleared")
  exit(0)
}
if cmd == "status" {
  if let r = current() { output(r) } else { print("idle") }
  exit(0)
}
if ["help", "--help", "-h"].contains(cmd) {
  print(help)
  exit(0)
}
guard
  (cmd == "windows" && argv.count == 2) || (cmd == "show" && (4...5).contains(argv.count))
    || (cmd == "preview" && argv.count == 5)
else { fail(help) }
let name = argv[1]
let matches = Target.visible().filter { w in
  (name == "#\(w.id)" || w.name.caseInsensitiveCompare(name) == .orderedSame) && w.width >= 80
    && w.height >= 50
}
guard !matches.isEmpty else { fail("No visible window for \(name). Check the app and Space.") }
if cmd == "windows" {
  for w in matches {
    print("\(w.name) #\(w.id) \(w.width)x\(w.height) at \(Int(w.rect.minX)),\(Int(w.rect.minY))")
  }
  exit(0)
}
guard argv.count >= 4, let sw = Double(argv[2]), let sh = Double(argv[3]), sw >= 1, sh >= 1,
  sw < 40000, sh < 40000
else { fail(help) }
let suitable = matches.filter {
  abs((Double($0.width) / Double($0.height)) / (sw / sh) - 1) < 0.012
}
guard suitable.count == 1, let w = suitable.first else {
  fail(
    "Ambiguous or changed geometry. Check windows and use '#ID' with current full-window dimensions."
  )
}
let seconds = cmd == "show" && argv.count > 4 ? Double(argv[4]) ?? -1 : 240
guard seconds >= 1, seconds <= 1800 else { fail("seconds must be 1...1800") }
let raw = FileHandle.standardInput.readDataToEndOfFile()
guard raw.count < 256000, let marks = try? JSONDecoder().decode([Mark].self, from: raw),
  (1...40).contains(marks.count), marks.allSatisfy({ $0.valid })
else { fail("Expected an array of 1-40 valid marks") }
let scene = Scene(
  id: UUID().uuidString, pid: w.pid, window: w.id, width: w.width, height: w.height, sourceW: sw,
  sourceH: sh, seconds: seconds, marks: marks)
if cmd == "preview" {
  guard argv.count == 5, w.width * w.height < 25_000_000 else { fail(help) }
  _ = NSApplication.shared
  let size = w.rect.size
  let image = NSImage(size: size)
  image.lockFocusFlipped(true)
  rgb(0x303133).setFill()
  NSRect(origin: .zero, size: size).fill()
  paint(scene, in: CGRect(origin: .zero, size: size))
  image.unlockFocus()
  guard let tiff = image.tiffRepresentation, let bmp = NSBitmapImageRep(data: tiff),
    let png = bmp.representation(using: .png, properties: [:])
  else { fail("No preview") }
  do { try png.write(to: URL(fileURLWithPath: argv[4]), options: .withoutOverwriting) } catch {
    fail("Cannot write preview: " + error.localizedDescription)
  }
  exit(0)
}
guard Bundle(url: agent)?.bundleIdentifier == bundle else {
  fail("Run ScreenPoint from its app bundle. See ./build.sh")
}
try save(JSONEncoder().encode(scene), to: inbox)
for i in 0..<100 {
  if i == 0 || i == 45 {
    if NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty {
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
      p.arguments = ["-g", agent.path, "--args", "--serve"]
      try p.run()
      p.waitUntilExit()
      if p.terminationStatus != 0 { fail("Cannot launch ScreenPoint") }
    }
  }
  if let r = current(), r.id == scene.id {
    output(r)
    exit(0)
  }
  usleep(50000)
}
fail("No display acknowledgement. Check screenpoint status")
