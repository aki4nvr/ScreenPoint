import Cocoa
import Darwin

let fm = FileManager.default
let root = fm.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Caches/local.screenpoint.guide")
let inbox = root.appendingPathComponent("scene.json")
let inboxPath = inbox.path
let report = root.appendingPathComponent("status.json")
let bundle = "local.screenpoint.guide"
let jsonEncoder = JSONEncoder()
let jsonDecoder = JSONDecoder()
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
// Serialize a step's ID check and replacement with other CLI writers and clears.
func withSceneLock(_ operation: () throws -> Void) rethrows {
  let fd = open(root.path, O_RDONLY | O_EXLOCK)
  guard fd >= 0 else { fail("Cannot lock the guide directory") }
  defer { close(fd) }
  try operation()
}
func savedID() -> String? {
  guard let data = try? Data(contentsOf: inbox) else { return nil }
  return try? jsonDecoder.decode(Scene.self, from: data).id
}
struct FileStamp: Equatable {
  let sec: Int
  let nsec: Int
  let ino: UInt64
  var date: Date { Date(timeIntervalSince1970: Double(sec) + Double(nsec) * 1e-9) }
}
func fileStamp(_ path: String) -> FileStamp? {
  var st = stat()
  guard stat(path, &st) == 0 else { return nil }
  return FileStamp(sec: st.st_mtimespec.tv_sec, nsec: st.st_mtimespec.tv_nsec, ino: st.st_ino)
}
final class RootWatcher {
  private let kq: Int32
  private let dirFD: Int32
  private var watchedPID: pid_t = 0

  init(path: String) {
    kq = kqueue()
    dirFD = open(path, O_EVTONLY)
    if kq >= 0 && dirFD >= 0 {
      var ev = kevent(
        ident: UInt(dirFD), filter: Int16(EVFILT_VNODE),
        flags: UInt16(EV_ADD | EV_CLEAR),
        fflags: UInt32(NOTE_WRITE | NOTE_RENAME | NOTE_DELETE),
        data: 0, udata: nil)
      _ = kevent(kq, &ev, 1, nil, 0, nil)
    }
  }

  deinit {
    if dirFD >= 0 { close(dirFD) }
    if kq >= 0 { close(kq) }
  }

  // Returns false if the process has already exited.
  @discardableResult
  func watchProcess(_ pid: pid_t) -> Bool {
    guard kq >= 0, pid > 0 else { return true }
    if pid == watchedPID { return true }
    var ev = kevent(
      ident: UInt(pid), filter: Int16(EVFILT_PROC),
      flags: UInt16(EV_ADD | EV_ONESHOT),
      fflags: UInt32(NOTE_EXIT), data: 0, udata: nil)
    if kevent(kq, &ev, 1, nil, 0, nil) == 0 {
      watchedPID = pid
      return true
    }
    return errno != ESRCH
  }

  func wait(timeoutMs: Int) {
    let clamped = max(1, timeoutMs)
    guard kq >= 0 && dirFD >= 0 else {
      usleep(useconds_t(clamped * 1000))
      return
    }
    var ev = kevent()
    var ts = timespec(tv_sec: clamped / 1000, tv_nsec: (clamped % 1000) * 1_000_000)
    _ = kevent(kq, nil, 0, &ev, 1, &ts)
  }
}
struct Receipt: Codable {
  let id: String, state: String, count: Int, frame: [Int], clippedAreas: Int, process: Int,
    passthrough: Bool
  let follow: Bool?, change: GuideChange?
}
func current() -> Receipt? {
  guard let data = try? Data(contentsOf: report),
    let r = try? jsonDecoder.decode(Receipt.self, from: data)
  else { return nil }
  let pid = pid_t(r.process)
  if kill(pid, 0) != 0 && errno == ESRCH { return nil }
  guard NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == bundle else {
    return nil
  }
  return r
}
func output(_ r: Receipt) { print(String(decoding: try! jsonEncoder.encode(r), as: UTF8.self)) }
class Overlay: NSObject, NSApplicationDelegate {
  var panel: NSPanel!, status: NSStatusItem!, view = Canvas()
  var scene: Scene?, timeLeft = 0.0, deadline = Date.distantPast, last = Date(), showed = false
  var state = "", frame: [Int] = [], count = -1
  var changed: FileStamp?
  var timer: Timer?
  var dirSource: DispatchSourceFileSystemObject?
  var screenHeight: CGFloat = 0
  var follow: Follow?
  func applicationDidFinishLaunching(_ notice: Notification) {
    screenHeight = NSScreen.screens.first?.frame.maxY ?? 0
    panel = NSPanel(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.title = "ScreenPoint"
    panel.animationBehavior = .none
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
    let icon = Bundle.main.url(forResource: "MenuBarTemplate", withExtension: "svg")
      .flatMap { NSImage(contentsOf: $0) } ?? NSImage(systemSymbolName: "scope", accessibilityDescription: nil)
    icon?.isTemplate = true
    icon?.accessibilityDescription = "结束屏幕标注"
    status.button?.image = icon
    status.button?.target = self
    status.button?.action = #selector(closeGuide)
    status.button?.toolTip = "ScreenPoint · 点此清除标注并退出"
    let dirFD = open(root.path, O_EVTONLY)
    if dirFD >= 0 {
      let src = DispatchSource.makeFileSystemObjectSource(
        fileDescriptor: dirFD, eventMask: .write, queue: .main)
      src.setEventHandler { [weak self] in self?.handleRootChange() }
      src.setCancelHandler { close(dirFD) }
      src.resume()
      dirSource = src
    }
    tick()
    let t = Timer(timeInterval: 0.16, repeats: true) { [weak self] _ in self?.tick() }
    RunLoop.main.add(t, forMode: .common)
    timer = t
    NotificationCenter.default.addObserver(
      self, selector: #selector(screensChanged),
      name: NSApplication.didChangeScreenParametersNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(closeGuide), name: NSWorkspace.willSleepNotification, object: nil)
  }
  @objc func screensChanged() {
    screenHeight = NSScreen.screens.first?.frame.maxY ?? 0
  }
  func handleRootChange() {
    let stamp = fileStamp(inboxPath)
    if stamp == nil {
      closeGuide()
    } else if stamp != changed {
      tick()
    }
  }
  @objc func closeGuide() {
    timer?.invalidate()
    timer = nil
    dirSource?.cancel()
    dirSource = nil
    panel.orderOut(nil)
    withSceneLock {
      if savedID() == scene?.id { try? fm.removeItem(at: inbox) }
      try? fm.removeItem(at: report)
    }
    exit(0)
  }
  func update(_ s: String, _ f: [Int] = [], _ n: Int = 0) {
    if s == state && f == frame && n == count { return }
    state = s
    frame = f
    count = n
    let r = Receipt(
      id: scene?.id ?? "", state: s, count: scene?.marks.count ?? 0, frame: f, clippedAreas: n,
      process: Int(getpid()), passthrough: panel.ignoresMouseEvents,
      follow: scene?.follow, change: follow?.change)
    if let data = try? jsonEncoder.encode(r) { try? save(data, to: report) }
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
    guard let m = fileStamp(inboxPath) else {
      closeGuide()
      return
    }
    if m != changed {
      guard let data = try? Data(contentsOf: inbox),
        let next = try? jsonDecoder.decode(Scene.self, from: data),
        !next.marks.isEmpty, next.marks.allSatisfy({ $0.valid })
      else {
        closeGuide()
        return
      }
      if changed == nil && now.timeIntervalSince(m.date) > 15 {
        closeGuide()
        return
      }
      scene = next
      follow = next.follow == true
        ? Follow(id: next.window, pid: next.pid, width: next.width, height: next.height) : nil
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
    if follow?.change != nil { return }
    let list = Target.visible(includeNames: false)
    if follow?.observe(list) != nil {
      hide("changed")
      return
    }
    guard let idx = list.firstIndex(where: { $0.id == scene.window && $0.pid == scene.pid }) else {
      if follow == nil && NSRunningApplication(processIdentifier: pid_t(scene.pid)) == nil {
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
    // Only walkthrough events are process-specific. Any foreground window
    // returned by Target.visible can obscure a mark, including another app's menu.
    for front in list.prefix(idx) {
      let overlap = rect.intersection(front.rect)
      if overlap.isNull || overlap.isEmpty { continue }
      if overlap == rect {
        hide("covered")
        return
      }
      holes.append(overlap.offsetBy(dx: -rect.minX, dy: -rect.minY))
    }
    if !showed || view.holes != holes {
      view.marks = scene.visibleMarks(behind: holes)
      view.holes = holes
      view.needsDisplay = true
    }
    guard !view.marks.isEmpty else {
      hide("target-covered")
      return
    }
    let dest = CGRect(
      x: rect.minX, y: screenHeight - rect.maxY, width: rect.width, height: rect.height)
    if panel.frame.size != dest.size {
      panel.setFrame(dest, display: false)
      view.needsDisplay = true
    } else if panel.frame.origin != dest.origin {
      panel.setFrameOrigin(dest.origin)
    }
    // Keep the click-through overlay above its menu only while that menu is targeted.
    let level = w.layer == 0 ? NSWindow.Level.floating : NSWindow.Level(rawValue: w.layer + 1)
    if panel.level != level { panel.level = level }
    if !showed || !panel.isVisible {
      panel.orderFrontRegardless()
      showed = true
    }
    if view.needsDisplay { view.displayIfNeeded() }
    follow?.didShow(in: list)
    update("shown", w.frame, holes.count)
  }
}
var argv = Array(CommandLine.arguments.dropFirst())
let cmd = argv.first ?? "help"
let help = """
  screenpoint windows 'KiCad'
  screenpoint show 'KiCad' 1882 1292 [seconds] < marks.json
  screenpoint show '#1234' 1882 1292 120 [--window-rect X Y WIDTH HEIGHT] [--follow] [--after ID] < marks.json
  screenpoint wait ID [seconds]
  screenpoint preview 'KiCad' 1882 1292 /tmp/practice.png [--window-rect X Y WIDTH HEIGHT] < marks.json
  screenpoint status
  screenpoint clear [ID]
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
  guard argv.count == 1 || (argv.count == 2 && UUID(uuidString: argv[1]) != nil) else { fail(help) }
  let watcher = RootWatcher(path: root.path)
  if let active = current() { watcher.watchProcess(pid_t(active.process)) }
  withSceneLock {
    if argv.count == 2 && savedID() != argv[1] { fail("Previous step stopped or replaced") }
    try? fm.removeItem(at: inbox)
  }
  let end = ProcessInfo.processInfo.systemUptime + 1.2
  while current() != nil {
    let remaining = Int((end - ProcessInfo.processInfo.systemUptime) * 1000)
    if remaining <= 0 { break }
    watcher.wait(timeoutMs: min(remaining, 100))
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
if cmd == "wait" {
  guard (2...3).contains(argv.count), UUID(uuidString: argv[1]) != nil else { fail(help) }
  let seconds = argv.count == 3 ? Int(argv[2]) ?? -1 : 30
  guard (1...1800).contains(seconds) else { fail("seconds must be 1...1800") }
  let watcher = RootWatcher(path: root.path)
  let end = ProcessInfo.processInfo.systemUptime + Double(seconds)
  while true {
    guard let receipt = current(), receipt.id == argv[1] else {
      print(#"{"state":"stopped"}"#)
      exit(0)
    }
    guard receipt.follow == true else { fail("Start the step with show --follow") }
    if receipt.change != nil {
      output(receipt)
      exit(0)
    }
    let remaining = end - ProcessInfo.processInfo.systemUptime
    if remaining <= 0 {
      print(#"{"state":"timeout"}"#)
      exit(0)
    }
    if !watcher.watchProcess(pid_t(receipt.process)) { continue }
    watcher.wait(timeoutMs: min(Int(remaining * 1000), 500))
  }
}
let following = cmd == "show" && argv.contains("--follow")
if following, let i = argv.firstIndex(of: "--follow") { argv.remove(at: i) }
var after: String?
if cmd == "show", let i = argv.firstIndex(of: "--after") {
  guard i >= 4, i + 1 < argv.count, UUID(uuidString: argv[i + 1]) != nil else { fail(help) }
  after = argv[i + 1]
  argv.removeSubrange(i...i + 1)
}
var windowRect: [CGFloat]?
if let index = argv.firstIndex(of: "--window-rect") {
  guard ["show", "preview"].contains(cmd), index >= 4, argv.count == index + 5 else { fail(help) }
  windowRect = argv.suffix(4).compactMap { Double($0).map { CGFloat($0) } }
  argv.removeLast(5)
}
guard
  (cmd == "windows" && argv.count == 2) || (cmd == "show" && (4...5).contains(argv.count))
    || (cmd == "preview" && argv.count == 5)
else { fail(help) }
let name = argv[1]
let needNames = cmd == "windows" || !name.hasPrefix("#")
let matches = Target.visible(includeNames: needNames).filter { w in
  w.selectable && (name == "#\(w.id)" ||
    ((cmd == "windows" || w.layer == 0) && w.name.caseInsensitiveCompare(name) == .orderedSame))
}
guard !matches.isEmpty else { fail("No visible window for \(name). Check the app and Space.") }
if cmd == "windows" {
  for w in matches {
    let suffix = w.layer == 0 ? "" : " layer=\(w.layer)"
    print("\(w.name) #\(w.id) \(w.width)x\(w.height) at \(Int(w.rect.minX)),\(Int(w.rect.minY))\(suffix)")
  }
  exit(0)
}
guard let sw = Double(argv[2]), let sh = Double(argv[3]),
  let mapping = WindowMapping(width: sw, height: sh, windowRect: windowRect)
else { fail("Invalid screenshot size or --window-rect. Use X Y WIDTH HEIGHT inside the image.") }
let suitable = matches.filter { mapping.matches($0.rect.size) }
guard suitable.count == 1, let w = suitable.first else {
  fail(
    "Ambiguous or changed geometry. Check windows and use '#ID' and measure the current window including its title bar. Use --window-rect for padded screenshots."
  )
}
let seconds = cmd == "show" && argv.count > 4 ? Double(argv[4]) ?? -1 : 240
guard seconds >= 1, seconds <= 1800 else { fail("seconds must be 1...1800") }
let raw = FileHandle.standardInput.readDataToEndOfFile()
guard raw.count < 256000, let marks = try? jsonDecoder.decode([Mark].self, from: raw),
  (1...40).contains(marks.count), marks.allSatisfy({ $0.valid })
else { fail("Expected an array of 1-40 valid marks") }
let projected = marks.compactMap { mapping.project($0, into: w.rect.size) }
guard projected.count == marks.count else {
  fail("Mark outside target window. Check --window-rect and mark coordinates in screenshot pixels.")
}
let scene = Scene(
  id: UUID().uuidString, pid: w.pid, window: w.id, width: w.width, height: w.height,
  seconds: seconds, marks: projected, follow: following ? true : nil)
if cmd == "preview" {
  guard argv.count == 5, w.width * w.height < 25_000_000 else { fail(help) }
  let size = w.rect.size
  let bg = cgRGB(0x303133)
  guard
    let png = renderPNG(size: size, { ctx in
      ctx.setFillColor(bg)
      ctx.fill(CGRect(origin: .zero, size: size))
      paint(scene.marks, in: CGRect(origin: .zero, size: size), context: ctx)
    })
  else { fail("No preview") }
  do { try png.write(to: URL(fileURLWithPath: argv[4]), options: .withoutOverwriting) } catch {
    fail("Cannot write preview: " + error.localizedDescription)
  }
  exit(0)
}
guard Bundle(url: agent)?.bundleIdentifier == bundle else {
  fail("Run ScreenPoint from its app bundle. See ./build.sh")
}
let watcher = RootWatcher(path: root.path)
try withSceneLock {
  if let after, current()?.id != after || savedID() != after {
    fail("Previous step stopped or replaced")
  }
  try save(jsonEncoder.encode(scene), to: inbox)
}
let deadline = ProcessInfo.processInfo.systemUptime + 5.0
var lastLaunch: TimeInterval?
while true {
  let active = current()
  if let r = active, r.id == scene.id {
    if following && r.follow != true { fail("Running overlay lacks --follow support") }
    output(r)
    exit(0)
  }
  let now = ProcessInfo.processInfo.systemUptime
  if now >= deadline { break }
  if let active {
    if !watcher.watchProcess(pid_t(active.process)) { continue }
  } else {
    let live = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
      .filter { !$0.isTerminated }
    if live.isEmpty {
      if lastLaunch == nil || now - lastLaunch! >= 2.25 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-g", agent.path, "--args", "--serve"]
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 { fail("Cannot launch ScreenPoint") }
        lastLaunch = now
        continue
      }
    } else if lastLaunch == nil, let pid = live.first?.processIdentifier {
      if !watcher.watchProcess(pid) { continue }
    }
  }
  let remaining = Int((deadline - ProcessInfo.processInfo.systemUptime) * 1000)
  if remaining <= 0 { break }
  watcher.wait(timeoutMs: min(remaining, lastLaunch == nil ? 30 : 100))
}
fail("No display acknowledgement. Check screenpoint status")
