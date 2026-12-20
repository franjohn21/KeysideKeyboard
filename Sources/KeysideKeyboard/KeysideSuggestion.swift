import Foundation

/// Supply a short-lived draft. No editor contents or identifiers are passed to this method.
public protocol KeysideSuggestionProvider: Sendable {
  func suggestion() async throws -> KeysideSuggestion?
}

public struct KeysideSuggestion: Equatable, Sendable {
  /// Reuse the same ID when returning the same draft.
  public let id: UUID
  public let text: String
  public let expiresAt: Date

  public init?(id: UUID, text: String, expiresAt: Date) {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty, trimmed.utf16.count <= 240, expiresAt.timeIntervalSince1970.isFinite,
          trimmed.rangeOfCharacter(from: .newlines.union(.controlCharacters)
            .subtracting(CharacterSet(charactersIn: "\u{200D}"))) == nil else { return nil }
    self.id = id
    self.text = trimmed
    self.expiresAt = expiresAt
  }

  // Compare whole graphemes so a tap never overwrites the user's capitalization or splits an emoji.
  func suffix(after prefix: String, at now: Date) -> String? {
    guard expiresAt > now, prefix.utf16.count <= 240, prefix.count < text.count,
          text.prefix(prefix.count).lowercased() == prefix.lowercased() else { return nil }
    return String(text.dropFirst(prefix.count))
  }
}

/// A document is an editing context, never proof of the recipient.
/// Keep only short-lived IDs to prevent replay across fields while this controller lives.
struct DraftSession {
  private(set) var document: UUID?
  private(set) var draft: KeysideSuggestion?
  private var seen: [UUID: Date] = [:]

  mutating func reset(for document: UUID?) {
    self.document = document
    draft = nil
  }

  mutating func offer(_ candidate: KeysideSuggestion, for document: UUID, at now: Date) -> Bool {
    seen = seen.filter { $0.value > now }
    guard self.document == document, seen[candidate.id] == nil,
          candidate.expiresAt > now, candidate.expiresAt.timeIntervalSince(now) <= 300 else { return false }
    seen[candidate.id] = candidate.expiresAt
    draft = candidate
    return true
  }

  func insertion(in document: UUID, prefix: String?, at now: Date) -> String? {
    guard self.document == document, let prefix else { return nil }
    return draft?.suffix(after: prefix, at: now)
  }
}
