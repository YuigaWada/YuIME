// Keep Japanese text and literal keystrokes separate until the entire
// composition is committed. No Latin keystroke is a conversion segment.
public struct LatinRun {
  public let japanese: Composition
  public let context: String
  public let left: String
  public let right: String
  public private(set) var literal = Composition()

  public init(japanese: Composition, context: String, left: String, right: String) {
    self.japanese = japanese
    self.context = context
    self.left = left
    self.right = right
  }
  public mutating func insert(_ text: String) { literal.insert(text) }
  public mutating func erase(forward: Bool) { literal.erase(forward: forward) }
  public mutating func move(_ delta: Int) {
    literal.applyEdit((literal.raw, min(literal.raw.count, max(0, literal.cursor + delta))))
  }
}

public struct ShiftTap {
  private var pressed: (key: UInt16, time: Double)?
  public init() {}
  public mutating func cancel() { pressed = nil }
  public mutating func changed(key: UInt16, down: Bool, time: Double) -> Bool {
    let old = pressed
    pressed = nil
    guard key == 56 || key == 60 else { return false }
    if down {
      if old == nil { pressed = (key, time) }
      return false
    }
    guard let old, old.key == key else { return false }
    return (0...0.4).contains(time - old.time)
  }
}
