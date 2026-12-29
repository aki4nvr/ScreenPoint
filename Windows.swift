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

// Arm only once the user can see the mark. Ignore unrelated apps, movement,
// and one-frame popups. A change requests observation, never confirms a click.
struct Follow {
  let target: Target
  private let originalFront: [Int]
  private let originalFrontSet: Set<Int>?
  private var pending: GuideChange?
  private(set) var change: GuideChange?

  init(target: Target, windows: [Target]) {
    self.target = target
    var ids = [Int]()
    for w in windows {
      if w.id == target.id { break }
      if w.pid == target.pid && w.selectable && !ids.contains(w.id) {
        ids.append(w.id)
      }
    }
    originalFront = ids
    originalFrontSet = ids.count > 8 ? Set(ids) : nil
  }

  @inline(__always)
  private func isOriginalFront(_ id: Int) -> Bool {
    if let set = originalFrontSet { return set.contains(id) }
    return originalFront.contains(id)
  }

  mutating func observe(_ windows: [Target]) -> GuideChange? {
    if let change { return change }
    let frontCount = originalFront.count
    var seenMask: UInt64 = 0
    var seenOverflow: Set<Int>?
    var foundTarget: Target?
    var next: GuideChange?
    for w in windows where w.pid == target.pid {
      if w.id == target.id {
        foundTarget = w
        break
      }
      if w.selectable && !isOriginalFront(w.id) {
        next = GuideChange(w.layer == 0 ? "window" : "popup", w)
        break
      }
      if frontCount > 0 {
        if frontCount <= 64 {
          if let idx = originalFront.firstIndex(of: w.id) {
            seenMask |= (UInt64(1) << idx)
          }
        } else if isOriginalFront(w.id) {
          if seenOverflow == nil { seenOverflow = Set<Int>(minimumCapacity: frontCount) }
          seenOverflow!.insert(w.id)
        }
      }
    }
    if next == nil {
      if let current = foundTarget {
        if current.width != target.width || current.height != target.height {
          next = GuideChange("resized", current)
        } else if frontCount > 0 {
          let allPresent: Bool
          if frontCount <= 64 {
            let fullMask = frontCount == 64 ? UInt64.max : (UInt64(1) << frontCount) - 1
            allPresent = seenMask == fullMask
          } else {
            allPresent = (seenOverflow?.count ?? 0) == frontCount
          }
          if !allPresent {
            next = GuideChange("uncovered", current)
          }
        }
      } else {
        next = GuideChange("disappeared")
      }
    }
    if next == pending { change = next }
    pending = next
    return change
  }
}
