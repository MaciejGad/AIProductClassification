import Foundation

actor RequestLimiter {
  private var available: Int
  private var queue: [(UUID, CheckedContinuation<Void, Error>)] = []

  init(limit: Int) { available = limit }

  func withPermit<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
    try Task.checkCancellation()
    if available > 0 {
      available -= 1
    } else {
      let id = UUID()
      try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
          queue.append((id, continuation))
        }
      } onCancel: {
        Task { await self.cancel(id) }
      }
    }
    defer {
      if queue.isEmpty { available += 1 } else { queue.removeFirst().1.resume() }
    }
    try Task.checkCancellation()
    return try await operation()
  }

  private func cancel(_ id: UUID) {
    if let index = queue.firstIndex(where: { $0.0 == id }) {
      queue.remove(at: index).1.resume(throwing: CancellationError())
    }
  }
}
