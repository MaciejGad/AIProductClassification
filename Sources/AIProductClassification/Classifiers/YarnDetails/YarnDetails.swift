import Foundation

public enum YarnComposition: String, Codable, CaseIterable, Sendable {
  case acrylic = "akryl i mieszanki"
  case alpaca = "alpaka"
  case angora = "angora"
  case bamboo = "bambus i mieszanki"
  case cotton = "bawełna i mieszanki"
  case silk = "jedwab i mieszanki"
  case cashmere = "kaszmir"
  case linen = "len i mieszanki"
  case mohair = "moher"
  case polyester = "poliester"
  case wool = "wełna i mieszanki"
  case other = "inny"
}

public struct YarnDetailsResult: Sendable {
  /// Nil when the description does not state the composition. `other` is a real category.
  public let composition: YarnComposition?
  /// Length of one skein in whole meters. Nil when the description does not state it.
  public let lengthMeters: Int?
  public let provider: String
  public let model: String
  public let promptVersion: String
  public let usage: TokenUsage?
  public let costUSD: Decimal?
  public let duration: Duration
}
