import Foundation

struct RetryPolicy: Sendable {
  let sleep: @Sendable (Duration) async throws -> Void
  static let standard = RetryPolicy { try await Task.sleep(for: $0) }

  func wait(attempt: Int, minimum: Double = 0) async throws {
    let ceiling = pow(2.0, Double(min(attempt, 5)))
    let jitter = Double.random(in: ceiling / 2...ceiling)
    let delay = max(jitter, minimum)
    try Task.checkCancellation()
    try await sleep(.seconds(delay))
    try Task.checkCancellation()
  }

  static func minimumDelay(_ value: String?, now: Date = Date()) -> Double? {
    guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
    if !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }) { return Double(value) }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    return formatter.date(from: value)?.timeIntervalSince(now)
  }
}
