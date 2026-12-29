import Cocoa

private let selfPID = Int(getpid())
private let floatingLayer = NSWindow.Level.floating.rawValue
private let modalPanelLayer = NSWindow.Level.modalPanel.rawValue
private let mainMenuLayer = NSWindow.Level.mainMenu.rawValue
private let popUpMenuLayer = NSWindow.Level.popUpMenu.rawValue
private let keyOwnerPID = Unmanaged.passUnretained(kCGWindowOwnerPID).toOpaque()
private let keyWindowNumber = Unmanaged.passUnretained(kCGWindowNumber).toOpaque()
private let keyOwnerName = Unmanaged.passUnretained(kCGWindowOwnerName).toOpaque()
private let keyBounds = Unmanaged.passUnretained(kCGWindowBounds).toOpaque()
private let keyLayer = Unmanaged.passUnretained(kCGWindowLayer).toOpaque()
private let keyAlpha = Unmanaged.passUnretained(kCGWindowAlpha).toOpaque()
private let cfNumberTypeID = CFNumberGetTypeID()
private let cfStringTypeID = CFStringGetTypeID()
private let cfDictTypeID = CFDictionaryGetTypeID()

@inline(__always)
private func isAllowedLayer(_ layer: Int) -> Bool {
  layer == 0 || layer == floatingLayer || layer == modalPanelLayer
    || layer == mainMenuLayer || layer == popUpMenuLayer
}

@inline(__always)
private func cfInt(_ dict: CFDictionary, _ key: UnsafeRawPointer) -> Int? {
  guard let raw = CFDictionaryGetValue(dict, key),
    CFGetTypeID(unsafeBitCast(raw, to: CFTypeRef.self)) == cfNumberTypeID
  else {
    return nil
  }
  var value = 0
  return CFNumberGetValue(unsafeBitCast(raw, to: CFNumber.self), .nsIntegerType, &value)
    ? value : nil
}

@inline(__always)
private func cfDouble(_ dict: CFDictionary, _ key: UnsafeRawPointer) -> Double? {
  guard let raw = CFDictionaryGetValue(dict, key),
    CFGetTypeID(unsafeBitCast(raw, to: CFTypeRef.self)) == cfNumberTypeID
  else {
    return nil
  }
  var value = 0.0
  return CFNumberGetValue(unsafeBitCast(raw, to: CFNumber.self), .doubleType, &value)
    ? value : nil
}

struct Target {
  let id: Int, pid: Int, name: String, rect: CGRect
  var layer = 0
  var width: Int { Int(rect.width.rounded()) }
  var height: Int { Int(rect.height.rounded()) }
  var frame: [Int] { [Int(rect.minX), Int(rect.minY), width, height] }
  var selectable: Bool { layer == 0 ? width >= 80 && height >= 50 : width >= 24 && height >= 16 }

  static func visible(includeNames: Bool = true) -> [Target] {
    guard
      let rawList = CGWindowListCopyWindowInfo(
        [.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
    else { return [] }
    let count = CFArrayGetCount(rawList)
    var results = [Target]()
    results.reserveCapacity(min(count, 32))
    for i in 0..<count {
      guard let ptr = CFArrayGetValueAtIndex(rawList, i) else { continue }
      let dict = unsafeBitCast(ptr, to: CFDictionary.self)
      guard let layer = cfInt(dict, keyLayer), isAllowedLayer(layer),
        let pid = cfInt(dict, keyOwnerPID), pid != selfPID,
        (cfDouble(dict, keyAlpha) ?? 1) > 0.01,
        let id = cfInt(dict, keyWindowNumber),
        let rawBounds = CFDictionaryGetValue(dict, keyBounds),
        CFGetTypeID(unsafeBitCast(rawBounds, to: CFTypeRef.self)) == cfDictTypeID
      else { continue }
      var rect = CGRect.zero
      guard
        CGRectMakeWithDictionaryRepresentation(
          unsafeBitCast(rawBounds, to: CFDictionary.self), &rect),
        rect.width > 5, rect.height > 5,
        let rawName = CFDictionaryGetValue(dict, keyOwnerName),
        CFGetTypeID(unsafeBitCast(rawName, to: CFTypeRef.self)) == cfStringTypeID
      else { continue }
      let name = includeNames ? (unsafeBitCast(rawName, to: CFString.self) as String) : ""
      results.append(Target(id: id, pid: pid, name: name, rect: rect, layer: layer))
    }
    return results
  }
}

struct GuideChange: Codable, Equatable {
  let reason: String
  let window: Int?
  let layer: Int?
  let frame: [Int]?

  init(_ reason: String, _ target: Target? = nil) {
    self.reason = reason
    window = target?.id
    layer = target?.layer
    frame = target?.frame
  }
}

// Track target loss and resizing immediately. Start tracking front windows
// once the mark is visible, so uncovering the first mark won't end the step.
struct Follow {
  private let id: Int, pid: Int, width: Int, height: Int
  private var originalFront: Set<Int>?
  private var pending: GuideChange?
  private(set) var change: GuideChange?

  init(id: Int, pid: Int, width: Int, height: Int) {
    self.id = id
    self.pid = pid
    self.width = width
    self.height = height
  }

  mutating func didShow(in windows: [Target]) {
    guard originalFront == nil else { return }
    originalFront = Set(windows.prefix { $0.id != id }
      .filter { $0.pid == pid && $0.selectable }.map(\.id))
  }

  private func detect(_ windows: [Target]) -> GuideChange? {
    guard let index = windows.firstIndex(where: { $0.id == id && $0.pid == pid }) else {
      return GuideChange("disappeared")
    }
    let current = windows[index]
    if current.width != width || current.height != height {
      return GuideChange("resized", current)
    }
    guard let originalFront else { return nil }
    var remaining = originalFront
    for w in windows[..<index] where w.pid == pid && w.selectable {
      if remaining.remove(w.id) == nil {
        return GuideChange(w.layer == 0 ? "window" : "popup", w)
      }
    }
    return remaining.isEmpty ? nil : GuideChange("uncovered", current)
  }

  mutating func observe(_ windows: [Target]) -> GuideChange? {
    if let change { return change }
    let next = detect(windows)
    if next == pending { change = next }
    pending = next
    return change
  }
}
