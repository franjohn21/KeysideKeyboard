import Foundation
import KeysideKeyboard

private struct SampleProvider: KeysideSuggestionProvider {
  func suggestion() async throws -> KeysideSuggestion? {
    KeysideSuggestion(
      id: UUID(),
      text: "I can do Thursday afternoon. Does three work for you?",
      expiresAt: Date().addingTimeInterval(60)
    )
  }
}

final class KeyboardViewController: KeysideInputViewController {
  override var suggestionProvider: (any KeysideSuggestionProvider)? { SampleProvider() }
}
