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
    print("Mark validation, example data and arrow geometry passed.")
  }
}
