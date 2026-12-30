import Foundation

public struct PanelPreferences: Codable, Equatable {
  public enum Appearance: String, Codable { case system, light, dark }
  public var theme: PanelTheme = .neobrutalism
  public var compact = true
  public var numbers = true
  public var hints = false
  public var appearance: Appearance = .system
  public init() {}

  private enum CodingKeys: String, CodingKey { case theme, compact, numbers, hints, appearance }
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    if let value = try c.decodeIfPresent(String.self, forKey: .theme) {
      guard
        let theme = PanelTheme.allCases.first(where: {
          $0.rawValue.lowercased() == value.lowercased()
        })
      else {
        throw DecodingError.dataCorruptedError(
          forKey: .theme, in: c, debugDescription: "Unknown panel theme")
      }
      self.theme = theme
    }
    compact = try c.decodeIfPresent(Bool.self, forKey: .compact) ?? compact
    numbers = try c.decodeIfPresent(Bool.self, forKey: .numbers) ?? numbers
    hints = try c.decodeIfPresent(Bool.self, forKey: .hints) ?? hints
    appearance = try c.decodeIfPresent(Appearance.self, forKey: .appearance) ?? appearance
  }
}
