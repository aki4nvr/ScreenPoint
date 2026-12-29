import Cocoa

@main
struct Checks {
  static func main() throws {
    let decoder = JSONDecoder()
    for path in ["kicad.json", "examples/switch.json"] {
      let marks = try decoder.decode(
        [Mark].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
      precondition(!marks.isEmpty && marks.allSatisfy(\.valid))
      let copy = try decoder.decode([Mark].self, from: JSONEncoder().encode(marks))
      precondition(copy.count == marks.count && copy.allSatisfy(\.valid))
    }
    for kind in ["box", "oval"] {
      precondition(!Mark(kind: kind, rect: [1, 2]).valid)
      precondition(!Mark(kind: kind, rect: [0, 0, -3, 7]).valid)
      precondition(Mark(kind: kind, rect: [1, 2, 3, 4]).valid)
    }
    for kind in ["arrow", "pen", "line"] {
      precondition(Mark(kind: kind, points: [0, 0, 30, 40]).valid)
      precondition(!Mark(kind: kind, points: [0, 0, 30]).valid)
      precondition(!Mark(kind: kind, points: [0, 0, 30, .infinity]).valid)
    }
    precondition(!Mark(kind: "missing").valid)
    precondition(!Mark(kind: "text", at: [0, 1]).valid)
    precondition(!Mark(kind: "text", at: [0, 1], label: String(repeating: "x", count: 121)).valid)
    precondition(Mark(kind: "text", at: [0, 1], label: "开关").valid)
    let box = CGRect(x: 10, y: 20, width: 30, height: 40)
    precondition(edge(box, toward: CGPoint(x: 100, y: 40), gap: 6) == CGPoint(x: 46, y: 40))
    let round = edge(
      CGRect(x: 0, y: 0, width: 100, height: 100),
      toward: CGPoint(x: 200, y: 200), gap: 6, oval: true)
    precondition(abs(hypot(round.x - 50, round.y - 50) - 56) < 0.001)

    // A 711 × 700 pt project picker in an image with padding on top and right.
    // The image and the window have the same aspect ratio. That alone cannot
    // distinguish the two coordinate spaces.
    let picker = CGSize(width: 711, height: 700)
    let full = WindowMapping(width: 1422, height: 1400)!
    let padded = WindowMapping(width: 1422, height: 1400, windowRect: [0, 46, 1375, 1354])!
    precondition(full.matches(picker) && padded.matches(picker))
    let button = Mark(kind: "oval", rect: [1072, 201, 116, 72], at: [930, 385])
    let naive = full.project(button, into: picker)!.targetPoint!
    let corrected = padded.project(button, into: picker)!
    let center = corrected.targetPoint!
    precondition(abs(center.x - 584.3) < 0.1 && abs(center.y - 98.75) < 0.1)
    precondition(center.x - naive.x > 19 && naive.y - center.y > 19)
    precondition(abs(corrected.at![1] - 175.26) < 0.1)
    precondition(abs(corrected.rect![2] - 59.98) < 0.1)
    precondition(abs(corrected.rect![3] - 37.22) < 0.1)
    precondition(padded.project(Mark(kind: "arrow", points: [0, 80, 8, 20]), into: picker) == nil)

    // A file sheet in a composite image. Map only the sheet, including
    // non-zero origins, and never apply the parent window's scale.
    let sheet = WindowMapping(width: 1760, height: 896, windowRect: [0, 161, 1127, 574])!
    let sheetSize = CGSize(width: 880, height: 448)
    precondition(sheet.matches(sheetSize) && !sheet.matches(picker))
    let tip = sheet.project(Mark(kind: "arrow", points: [500, 500, 1051, 694]), into: sheetSize)!
    precondition(abs(tip.targetPoint!.x - 820.66) < 0.1 && abs(tip.targetPoint!.y - 416) < 0.1)
    let offset = WindowMapping(width: 1800, height: 1000, windowRect: [80, 90, 1560, 760])!
    let size = CGSize(width: 780, height: 380)
    for kind in ["pen", "line", "arrow"] {
      let mark = Mark(kind: kind, points: [80, 90, 450, 494, 1274, 494])
      precondition(offset.project(mark, into: size)?.points == [0, 0, 185, 202, 597, 202])
    }
    for scale: CGFloat in [1, 1.5, 2, 3] {
      let capture = WindowMapping(width: 780 * scale, height: 380 * scale)!
      let label = Mark(kind: "text", at: [185 * scale, 202 * scale], label: "SW1")
      precondition(capture.project(label, into: size)?.at == [185, 202])
    }
    for rect: [CGFloat] in [
      [0, 0, 0, 5], [-1, 2, 3, 4], [0, 0, 101, 10],
      [0, 99, 100, 2], [0, 0, .nan, 5], [0, 2, 3],
    ] {
      precondition(WindowMapping(width: 100, height: 100, windowRect: rect) == nil)
    }
    let scene = Scene(
      id: "test", pid: 0, window: 0, width: 711, height: 700, seconds: 1,
      marks: [corrected, Mark(kind: "arrow", points: [0, 0, 10, 10])])
    let cover = CGRect(x: 550, y: 80, width: 80, height: 40)
    precondition(scene.visibleMarks(behind: [cover]).map(\.kind) == ["arrow"])
    precondition(
      scene.visibleMarks(behind: [cover, CGRect(x: 0, y: 0, width: 30, height: 30)]).isEmpty)
    precondition(scene.visibleMarks(behind: []).count == 2)
    precondition(scene.visibleMarks(behind: [cover]).first?.color == "mint")
    let base = Target(id: 1, pid: 22, name: "Test", rect: CGRect(origin: .zero, size: picker))
    let popup = Target(id: 2, pid: 22, name: "Test", rect: box, layer: 101)
    let unrelated = Target(id: 3, pid: 55, name: "Test", rect: box, layer: 101)
    let moved = Target(id: 1, pid: 22, name: "Test", rect: base.rect.offsetBy(dx: 23, dy: 20))
    let sheetWindow = Target(id: 4, pid: 22, name: "Test", rect: CGRect(origin: .zero, size: sheetSize))
    let resized = Target(id: 1, pid: 22, name: "Test", rect: sheetWindow.rect)
    func tracking(_ target: Target, shownIn windows: [Target]? = nil) -> Follow {
      var step = Follow(id: target.id, pid: target.pid, width: target.width, height: target.height)
      if let windows { step.didShow(in: windows) }
      return step
    }
    var follow = tracking(base, shownIn: [base])
    for sample in [[popup, base], [base], [unrelated, moved], [unrelated, moved], [popup, base]] {
      precondition(follow.observe(sample) == nil)
    }
    let event = GuideChange("popup", popup)
    precondition(follow.observe([popup, base]) == event)
    precondition(follow.observe([base]) == event)
    for (list, expected) in [
      ([sheetWindow, base], GuideChange("window", sheetWindow)),
      ([resized], GuideChange("resized", resized)),
      ([], GuideChange("disappeared")),
    ] {
      var step = tracking(base, shownIn: [base])
      precondition(step.observe(list) == nil && step.observe(list) == expected)
    }
    var dismissed = tracking(popup, shownIn: [popup, base])
    precondition(dismissed.observe([base]) == nil)
    precondition(dismissed.observe([base]) == GuideChange("disappeared"))
    for (list, expected) in [([resized], GuideChange("resized", resized)), ([], GuideChange("disappeared"))] {
      var unshown = tracking(base)
      precondition(unshown.observe([popup, base]) == nil)
      precondition(unshown.observe(list) == nil && unshown.observe(list) == expected)
    }
    var covered = tracking(base, shownIn: [popup, base])
    precondition(covered.observe([popup, base]) == nil)
    precondition(covered.observe([base]) == nil)
    precondition(covered.observe([base]) == GuideChange("uncovered", base))
    print("Menu, sheet, debounce, movement, unrelated apps and latched changes passed.")
    print("Padded picker, sheet, scaling, clipping and arrow geometry passed.")
  }
}
