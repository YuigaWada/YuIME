import Foundation

public struct PanelPreferences: Codable, Equatable {
  public enum Appearance: String, Codable { case system, light, dark }
  public var theme: PanelTheme = .neobrutalism
  public var compact = true
  public var scale: CGFloat = 0.8
  public var numbers = true
  public var hints = false
  public var appearance: Appearance = .light
  public static let defaultIcon = "default"
  public var icon = defaultIcon

  public static let defaults: PanelPreferences = {
    guard let url = Bundle.main.url(forResource: "config", withExtension: "json"),
      let data = try? Data(contentsOf: url),
      let prefs = try? JSONDecoder().decode(PanelPreferences.self, from: data)
    else { return PanelPreferences() }
    return prefs
  }()
  public init() {}

  private enum CodingKeys: String, CodingKey {
    case theme, scale, compact, numbers, hints, appearance, icon
  }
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
    scale = try c.decodeIfPresent(CGFloat.self, forKey: .scale) ?? scale
    guard (0.5...2).contains(scale) else {
      throw DecodingError.dataCorruptedError(
        forKey: .scale, in: c, debugDescription: "Expected scale between 0.5 and 2")
    }
    compact = try c.decodeIfPresent(Bool.self, forKey: .compact) ?? compact
    numbers = try c.decodeIfPresent(Bool.self, forKey: .numbers) ?? numbers
    hints = try c.decodeIfPresent(Bool.self, forKey: .hints) ?? hints
    icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? icon
    appearance = try c.decodeIfPresent(Appearance.self, forKey: .appearance) ?? appearance
  }
}
