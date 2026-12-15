import Foundation

public enum YarnColor: String, Codable, CaseIterable, Sendable {
  case colorless = "bezbarwny"
  case beige = "beżowy"
  case white = "biały"
  case brown = "brązowy"
  case black = "czarny"
  case red = "czerwony"
  case purple = "fioletowy"
  case blue = "niebieski"
  case orange = "pomarańczowy"
  case pink = "różowy"
  case silver = "srebrny"
  case gray = "szary"
  case multicolor = "wielokolorowy"
  case green = "zielony"
  case gold = "złoty"
  case yellow = "żółty"
  case other = "inny"
}

public struct YarnClassificationInput: Sendable {
  public let name: String
  public let description: String
  public let image: ProductImage

  public init(name: String, description: String, image: ProductImage) {
    self.name = name
    self.description = description
    self.image = image
  }
}

public struct YarnClassificationResult: Sendable {
  public let color: YarnColor
  public let provider: String
  public let model: String
  public let promptVersion: String
  public let usage: TokenUsage?
  public let costUSD: Decimal?
  public let duration: Duration
}
