#if os(iOS)
import KeyboardKit
import SwiftUI
import UIKit

/// Subclass in your keyboard extension and override suggestionProvider to enable drafts.
open class KeysideInputViewController: KeyboardInputViewController {
  open var suggestionProvider: (any KeysideSuggestionProvider)? { nil }

  /// Override in the host extension to supply its app-specific KeyboardKit configuration.
  open var keyboardConfiguration: KeyboardApp {
    KeyboardApp(name: "Keyside", locales: [.english_us])
  }

  private let rowSize = RowSize()
  private var automaticShift = false
  private let bar = KeyboardSuggestions()
  private var active = false
  private var session = DraftSession()
  private var request: Task<Void, Never>?
  private var expiry: Task<Void, Never>?

  public override func viewDidLoad() {
    super.viewDidLoad()
    bar.onReply = { [weak self] in self?.acceptDraft() }
    bar.onWord = { [weak self] context, word in
      self?.complete(context, with: word)
    }
  }

  public override func viewWillSetupKeyboardKit() {
    setupKeyboardKit(for: keyboardConfiguration)
    services.actionHandler = TypingActionHandler(controller: self)
    state.keyboardSettings.spacebarLongPressBehavior = .moveInputCursor
  }

  public override func viewWillSetupKeyboardView() {
    let bar = self.bar
    let size = rowSize
    bar.onHeightChange = { [weak bar] height in
      guard size.height != height else { return }
      // Publish after SwiftUI finishes the current layout pass.
      DispatchQueue.main.async {
        guard let bar, size.height != height, bar.height(for: bar.bounds.width) == height else { return }
        size.height = height
      }
    }
    setupKeyboardView { controller in
      KeyboardView(
        services: controller.services,
        buttonContent: { $0.view },
        buttonView: { $0.view },
        collapsedView: { $0.view },
        emojiKeyboard: { $0.view },
        toolbar: { _ in
          SuggestionRow(bar: bar, size: size)
        }
      )
    }
  }

  private func refreshKeys(_ context: TypingContext, reset: Bool) {
    guard reset || automaticShift != context.capitalized else { return }
    automaticShift = context.capitalized
    if reset {
      // KeyboardKit finishes syncing its initial case after viewDidAppear.
      // Apply the field's capitalization once, without undoing manual Shift.
      guard let document = attachedDocumentID else { return }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.attachedDocumentID == document,
              self.automaticShift == context.capitalized else { return }
        self.setKeyboardCase(context.capitalized ? .uppercased : .lowercased)
      }
    } else if state.keyboardContext.keyboardCase != .capsLocked {
      setKeyboardCase(context.capitalized ? .uppercased : .lowercased)
    }
  }

  public override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    active = true
    refresh()
  }

  public override func viewWillDisappear(_ animated: Bool) {
    active = false
    reset(for: nil)
    super.viewWillDisappear(animated)
  }

  public override func textDidChange(_ textInput: UITextInput?) {
    super.textDidChange(textInput)
    refresh()
  }

  public override func selectionDidChange(_ textInput: UITextInput?) {
    super.selectionDidChange(textInput)
    refresh()
  }

  // During detachment UIKit can return nil even though the Swift getter requires a UUID.
  private var attachedDocumentID: UUID? {
    textDocumentProxy.perform(#selector(getter: UITextDocumentProxy.documentIdentifier))?
      .takeUnretainedValue() as? UUID
  }

  private var prefix: String? {
    let proxy = textDocumentProxy
    guard [.default, .asciiCapable].contains(proxy.keyboardType ?? .default),
          proxy.isSecureTextEntry != true, (proxy.selectedText ?? "").isEmpty,
          (proxy.documentContextAfterInput ?? "").isEmpty else { return nil }
    if !proxy.hasText { return "" }
    guard let before = proxy.documentContextBeforeInput, !before.isEmpty else { return nil }
    return before
  }

  private func reset(for id: UUID?) {
    request?.cancel()
    expiry?.cancel()
    session.reset(for: id)
    bar.show(reply: nil)
    bar.update(nil)
  }

  fileprivate func refresh() {
    guard active else { return }
    let id = attachedDocumentID
    let changed = session.document != id
    if changed { reset(for: id) }
    guard let id else { return }
    let context = TypingContext(textDocumentProxy)
    refreshKeys(context, reset: changed)
    if changed { reloadSuggestion() }
    bar.update(context)
    if let prefix, let suffix = session.insertion(in: id, prefix: prefix, at: Date()) {
      bar.show(reply: prefix + suffix)
    } else {
      bar.show(reply: nil)
    }
  }

  /// Revoke the current draft, including any pending result.
  public final func dismissSuggestion() {
    guard active else { return }
    reset(for: session.document)
    refresh()
  }

  /// Call on a new draft signal. Typing alone never triggers a provider request.
  public final func reloadSuggestion() {
    guard active, let id = attachedDocumentID, session.document == id, prefix == "",
          let provider = suggestionProvider else { return }
    request?.cancel()
    request = Task { [weak self] in
      let result = try? await provider.suggestion()
      guard !Task.isCancelled, let self, self.active, self.attachedDocumentID == id else { return }
      guard let draft = result else {
        self.dismissSuggestion()
        return
      }
      guard self.session.offer(draft, for: id, at: Date()) else { return }
      self.expiry?.cancel()
      self.expiry = Task { [weak self] in
        let delay = max(0, min(300, draft.expiresAt.timeIntervalSinceNow))
        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        guard !Task.isCancelled, let self else { return }
        self.session.reset(for: id)
        self.refresh()
      }
      self.refresh()
    }
  }

  private func acceptDraft() {
    guard active, let id = attachedDocumentID,
          let suffix = session.insertion(in: id, prefix: prefix, at: Date()) else {
      refresh()
      return
    }
    reset(for: id)
    textDocumentProxy.insertText(suffix)
    refresh()
  }

  private func complete(_ context: TypingContext, with word: String) {
    let proxy = textDocumentProxy
    guard active, let id = attachedDocumentID, id == session.document,
          context == TypingContext(proxy), let token = context.word else { return }
    for _ in token { proxy.deleteBackward() }
    proxy.insertText(word + " ")
    refresh()
  }
}

private final class RowSize: ObservableObject {
  @Published var height = KeyboardSuggestions.rowHeight
}

private struct SuggestionRow: View {
  let bar: KeyboardSuggestions
  @ObservedObject var size: RowSize
  var body: some View {
    SuggestionView(bar: bar).frame(height: size.height)
  }
}

private struct SuggestionView: UIViewRepresentable {
  let bar: KeyboardSuggestions
  func makeUIView(context: Context) -> KeyboardSuggestions { bar }
  func updateUIView(_ uiView: KeyboardSuggestions, context: Context) {}
}

// Refresh only after an edit commits. Never pass keys or editor contents to the provider.
private final class TypingActionHandler: StandardKeyboardActionHandler {
  override func action(
    for gesture: Keyboard.Gesture, on action: KeyboardAction
  ) -> KeyboardAction.GestureAction? {
    guard let perform = super.action(for: gesture, on: action) else { return nil }
    guard action.isInputAction || action == .backspace || action.isPrimaryAction else { return perform }
    return { controller in
      perform(controller)
      (controller as? KeysideInputViewController)?.refresh()
    }
  }
}
#endif
