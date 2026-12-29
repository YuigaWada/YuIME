// Some clients (notably terminal emulators) report a constant zero caret
// and expose only the marked text. Remember only consecutive local commits.
public struct LeftContext {
  public init() {}
  private var tail = ""
  private var end: Int?
  public private(set) var beforeCommit = ""

  public mutating func record(before: String, value: String, caret: Int?) {
    beforeCommit = String(before.suffix(20))
    tail = String((beforeCommit + value).suffix(20))
    end = caret
  }

  public func resolve(document: String?, caret: Int?, sameClient: Bool, hasSelection: Bool = false)
    -> String
  {
    let actual = document ?? ""
    if !actual.isEmpty {
      let line = actual.split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
        .last
      return String((line ?? "").suffix(20))
    }
    guard !hasSelection else { return "" }
    // One instance per active IMK input session. A terminal may switch
    // between zero and NSNotFound, with no stable client proxy or document.
    // Never apply this relaxation to a known positive document position.
    if (caret ?? 0) == 0 && (end ?? 0) == 0 { return tail }
    guard sameClient, caret == end else { return "" }
    return tail
  }
}
