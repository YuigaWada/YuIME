import AppKit
import Application
import Domain
import InputMethodKit

private let replacement = NSRange(location: NSNotFound, length: 0)

@objc(YuiController)
final class YuiController: IMKInputController {
  private let session = Session(roman, history, service)
  private lazy var panel = Candidates()
  private weak var previousClient: AnyObject?
  private var previousRange: NSRange?
  private var converting: Bool { session.state.converting }
  private var raw: String { session.state.raw }
  private var recent = LeftContext()
  private var left = ""
  private func beginReading(_ client: IMKTextInput) {
    // Capture once, before setMarkedText changes what the application reports.
    let selection = client.selectedRange()
    let pos: Int? = selection.location == NSNotFound ? nil : selection.location
    var document: String?
    if let p = pos, p > 0 {
      let length = min(48, p)
      document =
        client.attributedSubstring(from: NSRange(location: p - length, length: length))?.string
    }
    left = recent.resolve(
      document: document, caret: pos,
      sameClient: previousClient === (client as AnyObject), hasSelection: selection.length != 0)
  }

  private func abandonContinuity() {
    previousClient = nil
    previousRange = nil
    recent = LeftContext()
  }
  private func render(_ client: IMKTextInput, replacing range: NSRange = replacement) {
    let s = session.displayed
    let marked = NSMutableAttributedString(
      string: s, attributes: [.underlineStyle: NSUnderlineStyle.single.rawValue])
    let selection: NSRange
    if let active = session.state.active {
      let start = session.leading.utf16.count + session.state.prefix.utf16.count
      selection = NSRange(location: start, length: active.value.utf16.count)
      marked.addAttribute(.underlineStyle, value: NSUnderlineStyle.thick.rawValue, range: selection)
    } else {
      let pos = session.caret
      selection = NSRange(location: min(pos, marked.length), length: 0)
    }
    client.setMarkedText(marked, selectionRange: selection, replacementRange: range)
    let position = client.markedRange().location
    if let draft = session.emoji {
      if draft.choices.isEmpty {
        panel.orderOut(nil)
      } else {
        panel.show(
          draft.choices.map(\.value), draft.index, client,
          session.caret - draft.text.utf16.count, reading: draft.text,
          emojiNames: draft.choices.map(\.name))
      }
    } else if session.latin {
      panel.show([], nil, client, session.caret, literal: session.literalText)
    } else if let p = session.state.active {
      let state = session.state
      let focus =
        state.parts.count > 1
        ? Candidates.Focus(words: state.parts.map(\.value), index: state.focus) : nil
      panel.show(
        p.choices, p.index, client, focus == nil ? selection.location : session.leading.utf16.count,
        focus: focus, reading: p.key)
    } else if raw.isEmpty {
      panel.orderOut(nil)
    } else if !session.waiting {
      // Keep the window anchored while the next result replaces its rows.
      let reading = roman.parse(raw)
      if !panel.isVisible {
        panel.show([reading], nil, client, session.leading.utf16.count, reading: reading)
      }
      session.predict(left) { [weak self, weak target = client as AnyObject] choices in
        guard let self, let target = target as? IMKTextInput,
          position == NSNotFound || target.markedRange().location == position
        else { return }
        self.panel.show(choices, nil, target, self.session.leading.utf16.count, reading: reading)
      }
    }
  }
  private func commit(_ client: IMKTextInput, restore: Bool = false) {
    guard !raw.isEmpty || session.mixed else { return }
    if session.mixed && session.displayed.isEmpty {
      session.cancel()
      panel.orderOut(nil)
      return
    }
    panel.orderOut(nil)
    let start = client.markedRange().location
    let value: String
    if restore {
      guard let saved = session.restore() else { return }
      value = saved
    } else {
      value = session.commit()
    }
    client.insertText(value, replacementRange: replacement)
    let end = client.selectedRange().location
    recent.record(before: left, value: value, caret: end == NSNotFound ? nil : end)
    left = String((left + value).suffix(20))
    previousClient = client as AnyObject
    previousRange = start == NSNotFound ? nil : NSRange(location: start, length: value.utf16.count)
    if !raw.isEmpty { render(client) }
  }

  // Never replace arbitrary text around the caret. Only re-mark the most
  // recent conversion in the same client with an unchanged, adjacent suffix.
  private func reopen(_ client: IMKTextInput) -> Bool {
    guard previousClient === (client as AnyObject), !converting, !session.waiting,
      let previousRange, let previous = session.previous
    else { return false }
    let mark = client.markedRange()
    let caret = client.selectedRange()
    let end = NSMaxRange(previousRange)
    if raw.isEmpty {
      guard mark.location == NSNotFound, caret.length == 0, caret.location == end else {
        return false
      }
    } else {
      guard mark.location == end, mark.length == session.displayed.utf16.count,
        caret.length == 0, caret.location == NSMaxRange(mark)
      else { return false }
    }
    let expected = previous + session.displayed
    let range = NSRange(location: previousRange.location, length: expected.utf16.count)
    guard let actual = client.attributedSubstring(from: range)?.string,
      actual.utf16.elementsEqual(expected.utf16), session.reopen()
    else { return false }
    left = recent.beforeCommit
    render(client, replacing: range)
    return true
  }
  override func commitComposition(_ sender: Any!) {
    if let client = sender as? IMKTextInput {
      if session.reopening { commit(client, restore: true) }
      if session.hasFollowing { commit(client) }
      commit(client)
    }
  }
  override func deactivateServer(_ sender: Any!) {
    tap.cancel()
    commitComposition(sender)
    abandonContinuity()
    left = ""
    session.reset()
    panel.orderOut(nil)
    super.deactivateServer(sender)
  }
  private var tap = ShiftTap()
  override func recognizedEvents(_ sender: Any!) -> Int {
    Int(NSEvent.EventTypeMask([.keyDown, .flagsChanged, .leftMouseDown]).rawValue)
  }

  private func toggleLatin(_ client: IMKTextInput) {
    if session.emoji != nil { return }
    if session.latin {
      session.endLatin(space: false)
    } else {
      if session.reopening { commit(client) }
      if raw.isEmpty && !session.mixed { beginReading(client) }
      session.beginLatin()
    }
    if session.displayed.isEmpty {
      if session.latin { panel.show([], nil, client, 0, literal: "") } else { panel.orderOut(nil) }
    } else {
      render(client)
    }
  }

  private func literalKey(_ event: NSEvent, _ client: IMKTextInput) -> Bool {
    let wasEmpty = session.displayed.isEmpty
    switch event.keyCode {
    case 36, 76:
      if wasEmpty {
        toggleLatin(client)
        return false
      }
      commit(client)
      return true
    case 49: session.endLatin(space: true)
    case 48:
      toggleLatin(client)
      return true
    case 53: session.cancel()
    case 51, 117: session.erase(forward: event.keyCode == 117)
    case 123, 124:
      session.move(event.keyCode == 123 ? -1 : 1, resize: false, context: "")
    default:
      guard let text = event.characters, !text.isEmpty,
        text.utf8.allSatisfy({ 33...126 ~= $0 })
      else {
        commitComposition(client)
        return false
      }
      session.insert(text)
    }
    if wasEmpty && session.displayed.isEmpty {
      if !session.latin { panel.orderOut(nil) }
    } else {
      render(client)
    }
    return true
  }

  private func emojiKey(_ event: NSEvent, _ client: IMKTextInput) -> Bool {
    let text = event.characters ?? ""
    if let draft = session.emoji {
      switch event.keyCode {
      case 53: session.cancelEmoji()
      case 51:
        if draft.name.isEmpty {
          session.cancelEmoji()
        } else {
          session.editEmoji(String(draft.name.dropLast()), catalog: emojiCatalog)
        }
      case 49, 125, 126, 48, 36, 76:
        guard !draft.choices.isEmpty else {
          session.abandonEmoji()
          return false
        }
        if [49, 125, 126].contains(event.keyCode) {
          session.stepEmoji(event.keyCode == 126 ? -1 : 1)
        } else {
          session.finishEmoji(pick: true)
        }
      default:
        if text == ":" {
          session.finishEmoji()
        } else if EmojiDraft.accepts(text) && draft.name.count < 64 {
          session.editEmoji(draft.name + text, catalog: emojiCatalog)
        } else {
          session.abandonEmoji()
          return false
        }
      }
    } else {
      guard text == ":" else { return false }
      if session.reopening { commit(client) }
      if raw.isEmpty && !session.mixed { beginReading(client) }
      session.beginEmoji()
    }
    render(client)
    return true
  }

  override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
    guard let client = sender as? IMKTextInput, let event else { return false }
    let flags = event.modifierFlags
    let code = event.keyCode
    let shift = flags.contains(.shift)
    let modifiers = flags.intersection([.control, .command, .option])
    if event.type == .flagsChanged {
      if modifiers.isEmpty {
        if tap.changed(key: code, down: shift, time: event.timestamp) { toggleLatin(client) }
      } else {
        tap.cancel()
      }
      return false
    }
    tap.cancel()
    if event.type == .leftMouseDown {
      commitComposition(client)
      abandonContinuity()
      return false
    }
    guard event.type == .keyDown else { return false }
    if code == 41 && modifiers == [.control] && !shift {
      toggleLatin(client)
      return true
    }
    if modifiers.isEmpty {
      if emojiKey(event, client) { return true }
      if !session.latin && shift, let key = event.characters, key.utf8.count == 1,
        key.first?.isASCII == true, key.first?.isLetter == true
      {
        if session.reopening { commit(client) }
        if raw.isEmpty && !session.mixed { beginReading(client) }
        session.beginLatin()
      }
      if session.latin { return literalKey(event, client) }
    }
    if code == 15
      && flags.intersection([.control, .shift, .command, .option]) == [.control, .shift]
    {
      return reopen(client)
    }
    if session.reopening && [53, 51, 117].contains(code) && !flags.contains(.control) {
      commit(client, restore: true)
      return true
    }
    if converting && flags.contains(.control) && (code == 117 || code == 51) {
      session.forget()
      render(client)
      return true
    }
    guard flags.intersection([.control, .command, .option]).isEmpty else {
      abandonContinuity()
      return false
    }
    if session.waiting {
      if !session.hasFollowing && ((code == 49 && !shift) || code == 125 || code == 126) {
        session.stepWhileWaiting(code == 126 ? -1 : 1)
        return true
      }
      if let text = event.characters, !text.isEmpty,
        text.utf8.allSatisfy({ 33...126 ~= $0 }),
        session.hasFollowing || !(1...9).contains(Int(text) ?? 0)
      {
        session.typeAhead(text)
        render(client)
        return true
      }
      if session.hasFollowing {
        commit(client)
      } else if ![53, 51, 117].contains(code) {
        session.finishRequested()
      }
    }
    if session.mixed && raw.isEmpty {
      switch code {
      case 36, 76:
        commit(client)
        return true
      case 51, 117: session.erase(forward: code == 117)
      case 53: session.cancel()
      case 49:
        session.beginLatin()
        session.endLatin(space: true)
      case 123, 124: session.move(code == 123 ? -1 : 1, resize: false, context: "")
      default:
        if let text = event.characters, text.utf8.allSatisfy({ 33...126 ~= $0 }) {
          return type(event, client)
        }
        commit(client)
        return false
      }
      render(client)
      return true
    }
    if code == 49 && shift {
      if converting { commit(client) }
      if raw.isEmpty {
        abandonContinuity()
        client.insertText(" ", replacementRange: replacement)
        return true
      }
    } else if !raw.isEmpty {
      switch code {
      case 36, 76:
        commit(client)
        return true
      case 53:
        session.cancel()
      case 51, 117: session.erase(forward: code == 117)
      case 49, 125, 126:
        if !converting {
          session.request(left) {
            [weak self, weak target = client as AnyObject] in
            guard let self, let target = target as? IMKTextInput else { return }
            if self.session.hasFollowing { self.commit(target) } else { self.render(target) }
          }
          return true
        }
        session.convert("", delta: code == 126 ? -1 : 1)
      case 48, 123, 124:
        let d = code == 123 || (code == 48 && shift) ? -1 : 1
        if !converting && code == 48 { session.convert(left) }
        session.move(d, resize: shift && code != 48, context: converting ? left : "")
      case 98, 97, 100, 101, 109:
        let kana = session.reading
        let kata = kana.applyingTransform(.hiraganaToKatakana, reverse: false) ?? kana
        let values: [UInt16: String] = [
          97: kana, 98: kata,
          100: kata.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? kata,
          101: raw.applyingTransform(.fullwidthToHalfwidth, reverse: true) ?? raw, 109: raw,
        ]
        guard let value = values[code] else { return false }
        session.replace(value)
      default:
        if converting, let n = Int(event.characters ?? ""), (1...9).contains(n) {
          if session.select(n) { commit(client) }
          return true
        }
        return type(event, client)
      }
      render(client)
      return true
    }
    return type(event, client)
  }
  private func type(_ event: NSEvent, _ client: IMKTextInput) -> Bool {
    guard let s = event.characters, !s.isEmpty, s.utf8.allSatisfy({ 32...126 ~= $0 }) else {
      abandonContinuity()
      return false
    }
    let justCommitted = converting
    if justCommitted { commit(client) }
    if raw.isEmpty && s == " " {
      abandonContinuity()
      return false
    }
    if raw.isEmpty && !session.mixed && !justCommitted { beginReading(client) }
    session.insert(s)
    render(client)
    return true
  }
}
