import Domain
import Foundation

public protocol LearningRepository {
  func ranked(_ key: String, _ candidates: [String]) -> [String]
  func update(_ key: String, _ word: String, remove: Bool)
}
public protocol Transliterator {
  func parse(_ raw: String, final: Bool) -> String
  func edit(_ raw: String, cursor: Int, forward: Bool, deleting: Bool) -> (raw: String, cursor: Int)
}

public final class Session {
  public private(set) var state = Composition()
  private let roman: Transliterator
  private let history: LearningRepository
  private let service: ConversionService
  private var pending: Conversion?
  private var queuedSteps = 0
  public func stepWhileWaiting(_ delta: Int) {
    if waiting && !hasFollowing { queuedSteps += delta }
  }
  public private(set) var waiting = false
  // Printable keys after Space start the next reading even when the
  // previous conversion has not yet reached the UI.
  private var following = Composition()
  public var hasFollowing: Bool { !following.raw.isEmpty }
  public func typeAhead(_ text: String) {
    guard waiting else { return }
    following.insert(text)
  }
  private var suspended: Composition?
  private var original: Composition?
  private var before = ""
  private var originalBefore = ""
  // Context preference stays local to this session. Persist only exact readings.
  private var preferred = [(Query, String)]()

  public init(_ roman: Transliterator, _ history: LearningRepository, _ service: ConversionService)
  {
    self.roman = roman
    self.history = history
    self.service = service
  }
  deinit { pending?.cancel() }
  public var reading: String { roman.parse(state.raw, final: true) }
  private var runs = [LatinRun]()
  public private(set) var latin = false
  public var literalText: String { latin ? (runs.last?.literal.raw ?? "") : "" }
  // IMK uses UTF-16 offsets in the displayed string, not raw keystrokes.
  public var literalStart: Int { leading.utf16.count - literalText.utf16.count }
  public var mixed: Bool { !runs.isEmpty }
  public var leading: String {
    runs.map { $0.left + $0.literal.raw }.joined()
  }
  private var trailing: String { runs.reversed().map(\.right).joined() }

  public func beginLatin() {
    guard !latin, !reopening else { return }
    finishRequested()
    if hasFollowing {
      // Preserve both halves of a Space followed by typing during inference.
      hold()
      state = following
      following = Composition()
    }
    hold()
    latin = true
  }

  private func hold() {
    invalidate()
    let cut = state.converting ? state.raw.count : state.cursor
    let left =
      state.converting ? state.surface : roman.parse(String(state.raw.prefix(cut)), final: true)
    let right = roman.parse(String(state.raw.dropFirst(cut)), final: false)
    runs.append(LatinRun(japanese: state, context: before, left: left, right: right))
    state = Composition()
    before = ""
  }
  private func restoreRun() {
    guard let run = runs.popLast() else { return }
    state = run.japanese
    before = run.context
    latin = false
  }
  public func endLatin(space: Bool) {
    guard latin else { return }
    if space { runs[runs.count - 1].insert(" ") }
    if runs.last?.literal.raw.isEmpty == true { restoreRun() }
    latin = false
  }

  public private(set) var emoji: EmojiDraft?

  public func beginEmoji() {
    guard emoji == nil, !reopening else { return }
    let wasLatin = latin
    if !latin { beginLatin() }
    emoji = EmojiDraft(wasLatin: wasLatin)
  }

  public func editEmoji(_ name: String, catalog: EmojiCatalog) {
    emoji?.update(name, catalog: catalog, limit: Self.previewLimit)
  }

  public func stepEmoji(_ delta: Int) { emoji?.step(delta) }

  public func cancelEmoji() {
    guard let draft = emoji else { return }
    emoji = nil
    if !draft.wasLatin { restoreRun() }
  }

  // Only explicitly picked suggestions may complete a prefix.
  public func finishEmoji(pick: Bool = false) {
    guard let draft = emoji else { return }
    emoji = nil
    let value =
      pick && !draft.choices.isEmpty
      ? draft.choices[draft.index ?? 0].value
      : draft.exact ?? (draft.name.isEmpty && !draft.wasLatin ? "：：" : ":" + draft.name + ":")
    insert(value)
    if !draft.wasLatin { endLatin(space: false) }
  }

  // A colon used as punctuation must still behave like the ordinary key.
  public func abandonEmoji() {
    guard let draft = emoji else { return }
    emoji = nil
    if !draft.wasLatin && runs.last?.japanese.converting == false {
      restoreRun()
      insert(":" + draft.name)
    } else {
      insert(draft.wasLatin ? ":" + draft.name : roman.parse(":" + draft.name, final: true))
      if !draft.wasLatin { endLatin(space: false) }
    }
  }

  public var displayed: String {
    guard let emoji, let run = runs.last else { return leading + currentText + trailing }
    let suffix = run.literal.raw.count - run.literal.cursor
    return String(leading.dropLast(suffix)) + emoji.text + String(leading.suffix(suffix)) + trailing
  }
  private var currentText: String {
    if hasFollowing { return reading + roman.parse(following.raw, final: false) }
    let text = state.converting ? state.surface : roman.parse(state.raw, final: false)
    return text + (suspended.map { roman.parse($0.raw, final: false) } ?? "")
  }
  public var caret: Int {
    if hasFollowing { return displayed.utf16.count }
    if latin, let run = runs.last {
      return leading.utf16.count - run.literal.raw.dropFirst(run.literal.cursor).utf16.count
        + (emoji?.text.utf16.count ?? 0)
    }
    return leading.utf16.count
      + roman.parse(String(state.raw.prefix(state.cursor)), final: false).utf16.count
  }
  public var reopening: Bool { suspended != nil }

  private func invalidate() {
    pending?.cancel()
    queuedSteps = 0
    pending = nil
    waiting = false
  }
  private func prepare(_ context: String) -> Conversion {
    let q = Query(reading, context + leading)
    if let pending, pending.query == q { return pending }
    invalidate()
    let job = service.submit(q)
    pending = job
    return job
  }
  public static let previewLimit = 5
  // Suggestions are read-only. Never change the marked text from this callback.
  public func predict(_ context: String, show: @escaping ([String]) -> Void = { _ in }) {
    guard !state.raw.isEmpty, !state.converting, !waiting else { return }
    let job = prepare(context)
    let display = { [weak self, weak job] in
      guard let self, let job, self.pending === job, !self.waiting,
        let r = job.result
      else { return }
      show(Array(self.ranked(job.query, r).choices.prefix(Self.previewLimit)))
    }
    if job.result != nil { display() } else { job.notify(display) }
  }
  private func ranked(_ q: Query, _ result: ResultSet) -> Segment {
    var choices = history.ranked(q.reading, result.words)
    if !q.before.isEmpty,
      let prior = preferred.last(where: { $0.0 == q })?.1 ?? result.contextualWord,
      let i = choices.firstIndex(of: prior)
    {
      choices.remove(at: i)
      choices.insert(prior, at: 0)
    }
    return Segment(q.reading, choices)
  }
  private func apply(_ job: Conversion) {
    guard job === pending, waiting else { return }
    let r = job.wait()
    pending = nil
    waiting = false
    before = job.query.before
    state.start(ranked(job.query, r), lengths: r.lengths, paths: r.paths)
    if queuedSteps != 0 { state.cycle(queuedSteps) }
    queuedSteps = 0
  }
  // The first Space promotes a speculative job. Only explicit conversion
  // may update marked text. Pending work cannot outlive the edit that owns it.
  public func request(_ context: String, render: @escaping () -> Void) {
    guard !state.raw.isEmpty, !state.converting else { return }
    let job = prepare(context)
    waiting = true
    if job.result != nil {
      apply(job)
      render()
      return
    }
    job.notify { [weak self, weak job] in
      guard let self, let job, self.pending === job, self.waiting else { return }
      self.apply(job)
      render()
    }
  }
  public func finishRequested() {
    if waiting, let pending { apply(pending) }
  }
  public func convert(_ context: String, delta: Int = 1) {
    if state.converting {
      state.cycle(delta)
      return
    }
    let job = prepare(context)
    waiting = true
    apply(job)
  }
  public func commit() -> String {
    abandonEmoji()
    finishRequested()
    let value = leading + (state.converting ? state.surface : reading) + trailing
    for run in runs { learn(run.japanese, run.context) }
    learn(state, before)
    original = !mixed && state.converting ? state : nil
    originalBefore = before
    resume()
    return value
  }
  private func learn(_ state: Composition, _ before: String) {
    var prefix = before
    for p in state.parts {
      let q = Query(p.key, prefix)
      if !q.before.isEmpty {
        preferred.removeAll { $0.0 == q }
        preferred.append((q, p.value))
        if preferred.count > 64 { preferred.removeFirst() }
      }
      history.update(p.key, p.value, remove: false)
      prefix += p.value
    }
  }
  private func resume() {
    emoji = nil
    latin = false
    runs.removeAll()
    invalidate()
    state = suspended ?? following
    following = Composition()
    suspended = nil
    before = ""
  }
  public var previous: String? { original?.surface }
  public func reopen() -> Bool {
    guard !mixed, !state.converting, !waiting, let original else { return false }
    invalidate()
    suspended = state
    state = original
    before = originalBefore
    state.reopen(resolve: resolvePart)
    return true
  }
  public func restore() -> String? {
    guard reopening else { return nil }
    let value = previous
    resume()
    return value
  }
  public func reset() {
    following = Composition()
    suspended = nil
    original = nil
    originalBefore = ""
    preferred.removeAll()
    resume()
  }
  public func forget() {
    guard let p = state.active else { return }
    preferred.removeAll { $0.0.reading == p.key && $0.1 == p.value }
    history.update(p.key, p.value, remove: true)
    state.forget()
  }
  public func insert(_ s: String) {
    invalidate()
    if latin { runs[runs.count - 1].insert(s) } else { state.insert(s) }
  }
  public func cancel() {
    if latin {
      restoreRun()
      return
    }
    if mixed && state.raw.isEmpty {
      runs.removeAll()
      invalidate()
      return
    }
    if waiting {
      invalidate()
      return
    }
    invalidate()
    state.cancel()
  }
  public func erase(forward: Bool) {
    let wasWaiting = waiting
    invalidate()
    guard !wasWaiting else { return }
    if mixed && state.raw.isEmpty {
      if forward && !latin { return }
      let i = runs.count - 1
      if runs[i].literal.raw.isEmpty {
        restoreRun()
        return
      }
      runs[i].erase(forward: forward)
      if runs[i].literal.raw.isEmpty { restoreRun() } else { latin = true }
      return
    }
    if state.converting {
      state.cancel()
      return
    }
    state.applyEdit(roman.edit(state.raw, cursor: state.cursor, forward: forward, deleting: true))
  }
  public func select(_ n: Int) -> Bool { state.select(number: n) }
  public func replace(_ value: String) {
    invalidate()
    state.start(Segment(reading, [value]))
  }
  public func move(_ d: Int, resize: Bool, context: String) {
    if mixed && state.raw.isEmpty {
      if !latin && d > 0 { return }
      latin = true
      runs[runs.count - 1].move(d)
      return
    }
    if resize && !state.converting && !state.raw.isEmpty { convert(context) }
    if !state.converting {
      state.applyEdit(roman.edit(state.raw, cursor: state.cursor, forward: d > 0, deleting: false))
      return
    }
    state.move(d, resize: resize, resolve: resolvePart)
  }

  private func resolvePart(_ key: String, _ prefix: String) -> Segment {
    let q = Query(key, before + prefix)
    return ranked(q, service.submit(q).wait())
  }
}
