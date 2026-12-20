#if os(iOS)
import UIKit

/// Subclass in your keyboard extension and override suggestionProvider to enable drafts.
open class KeysideInputViewController: UIInputViewController {
  open var suggestionProvider: (any KeysideSuggestionProvider)? { nil }

  private lazy var keys = KeyboardKeys(controller: self)
  private let bar = KeyboardSuggestions()
  private var active = false
  private var session = DraftSession()
  private var request: Task<Void, Never>?
  private var expiry: Task<Void, Never>?

  public override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor { traits in
      traits.userInterfaceStyle == .dark
        ? UIColor(white: 0.10, alpha: 1)
        : UIColor(red: 0.875, green: 0.88, blue: 0.90, alpha: 1)
    }
    if #available(iOS 26, *) {
      view.layer.cornerRadius = 30
      view.layer.cornerCurve = .continuous
      view.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
    }
    // Keep the keys fixed when the user starts editing the draft.
    let stack = UIStackView(arrangedSubviews: [bar, keys])
    stack.axis = .vertical
    stack.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(stack)
    let keysHeight: CGFloat = 212
    let height = view.heightAnchor.constraint(equalToConstant: keysHeight + KeyboardSuggestions.rowHeight)
    height.priority = .defaultHigh
    let row = bar.heightAnchor.constraint(equalToConstant: KeyboardSuggestions.rowHeight)
    bar.onHeightChange = { next in
      guard row.constant != next else { return }
      row.constant = next
      height.constant = keysHeight + next
    }
    NSLayoutConstraint.activate([
      height, row,
      stack.topAnchor.constraint(equalTo: view.topAnchor),
      stack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      stack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
    ])

    keys.onInput = { [weak self] input in
      guard let self else { return }
      switch input {
      case .text(let text): self.textDocumentProxy.insertText(text)
      case .delete: self.textDocumentProxy.deleteBackward()
      }
      self.refresh()
    }
    bar.onReply = { [weak self] in self?.acceptDraft() }
    bar.onWord = { [weak self] context, word in
      self?.complete(context, with: word)
    }
  }

  public override func viewWillLayoutSubviews() {
    super.viewWillLayoutSubviews()
    keys.updateGlobe(needed: needsInputModeSwitchKey)
  }

  public override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    active = true
    refresh()
  }

  public override func viewWillDisappear(_ animated: Bool) {
    active = false
    keys.stopDeleting()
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
  private var document: UUID? {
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

  private func refresh() {
    guard active else { return }
    let id = document
    let changed = session.document != id
    if changed { reset(for: id) }
    guard let id else { return }
    let context = TypingContext(textDocumentProxy)
    keys.setCapitalization(context.capitalized, reset: changed)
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
    guard active, let id = document, session.document == id, prefix == "",
          let provider = suggestionProvider else { return }
    request?.cancel()
    request = Task { [weak self] in
      let result = try? await provider.suggestion()
      guard !Task.isCancelled, let self, self.active, self.document == id else { return }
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
    guard active, let id = document,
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
    guard active, let id = document, id == session.document,
          context == TypingContext(proxy), let token = context.word else { return }
    for _ in token { proxy.deleteBackward() }
    proxy.insertText(word + " ")
    refresh()
  }
}
#endif
