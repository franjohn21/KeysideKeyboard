#if os(iOS)
import UIKit

// Only the last word is needed for local spelling. Nothing here is persisted.
struct TypingContext: Equatable {
  let capitalized: Bool
  let word: String?

  @MainActor init(_ proxy: UITextDocumentProxy) {
    let before = proxy.documentContextBeforeInput ?? ""
    let start = !proxy.hasText || before.last?.isNewline == true
    let boundary = before.last?.isWhitespace == true
    let previous = before.last(where: { !$0.isWhitespace })
    switch proxy.autocapitalizationType ?? .sentences {
    case .none: capitalized = false
    case .allCharacters: capitalized = true
    case .words: capitalized = start || boundary
    default: capitalized = start || (boundary && ".!?".contains(previous ?? " "))
    }
    let type = proxy.keyboardType ?? .default
    guard type == .default || type == .asciiCapable,
          proxy.autocorrectionType != .no, proxy.spellCheckingType != .no,
          (proxy.selectedText ?? "").isEmpty,
          (proxy.documentContextAfterInput ?? "").isEmpty,
          !before.isEmpty || !proxy.hasText else {
      word = nil
      return
    }
    let token = before.split(whereSeparator: { $0.isWhitespace }).last ?? ""
    if boundary || before.isEmpty {
      word = ""
    } else if token.count <= 32 && token.allSatisfy({ $0.isLetter || $0 == "'" || $0 == "’" }) {
      word = String(token)
    } else {
      word = nil
    }
  }
}

// On iOS 26 and later the system draws a rounded cap above the extension.
// Center the title in the visible strip while keeping the full button tappable.
private final class SuggestionButton: UIButton {
  static var titleLift: CGFloat {
    if #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .phone { return 8 }
    return 0
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let titleLabel, Self.titleLift > 0 else { return }
    let centeredY = bounds.midY - titleLabel.bounds.height / 2
    titleLabel.frame.origin.y = max(0, centeredY - Self.titleLift)
  }
}

final class KeyboardSuggestions: UIView {
  // Keep the regular spelling row and short drafts at the same height.
  static let rowHeight: CGFloat = 44
  private let inset: CGFloat = 9
  private let previewLines = 4

  var onHeightChange: ((CGFloat) -> Void)?
  var onReply: (() -> Void)?
  var onWord: ((TypingContext, String) -> Void)?
  private let words = UIStackView()
  private let draft = UIButton(type: .custom)
  private let preview = UILabel()
  private let measure = UILabel()
  private let chevron = UIImageView(image: UIImage(systemName: "chevron.down.circle.fill"))
  private var expanded = false
  private lazy var checker = UITextChecker()
  private var pending: Task<Void, Never>?
  private var context: TypingContext?

  init() {
    super.init(frame: .zero)
    words.distribution = .fillEqually
    for index in 0..<3 {
      let button = SuggestionButton(type: .system)
      button.isEnabled = false
      button.tintColor = .label
      button.titleLabel?.font = .systemFont(ofSize: 17)
      button.titleLabel?.adjustsFontSizeToFitWidth = true
      button.titleLabel?.minimumScaleFactor = 0.65
      button.addAction(UIAction { [weak self, weak button] _ in
        guard let self, let context = self.context, let title = button?.currentTitle else { return }
        self.onWord?(context, title)
      }, for: .touchUpInside)
      words.addArrangedSubview(button)
      if index > 0 {
        let line = UIView()
        line.backgroundColor = .separator
        line.isUserInteractionEnabled = false
        line.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(line)
        NSLayoutConstraint.activate([
          line.leadingAnchor.constraint(equalTo: button.leadingAnchor),
          line.centerYAnchor.constraint(equalTo: button.centerYAnchor, constant: -SuggestionButton.titleLift),
          line.widthAnchor.constraint(equalToConstant: 0.5),
          line.heightAnchor.constraint(equalToConstant: 22),
        ])
      }
    }
    draft.isHidden = true
    preview.font = .systemFont(ofSize: 16)
    preview.textColor = .label.withAlphaComponent(0.8)
    preview.lineBreakMode = .byTruncatingTail
    measure.font = preview.font
    measure.numberOfLines = 0
    chevron.tintColor = .tertiaryLabel
    chevron.contentMode = .scaleAspectFit
    draft.addSubview(preview)
    draft.addSubview(chevron)
    draft.addAction(UIAction { [weak self] _ in self?.tapDraft() }, for: .touchUpInside)
    for item in [words, draft] {
      addSubview(item)
      item.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        item.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
        item.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
        item.topAnchor.constraint(equalTo: topAnchor),
        item.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  // Measure with the same font and insets on both surfaces. Reserve space
  // for the chevron only when a full-width preview would already overflow.
  private func layout(for width: CGFloat) -> (height: CGFloat, overflow: Bool) {
    let available = width - 4 * inset
    guard preview.text != nil, available > 0 else { return (Self.rowHeight, false) }
    let size = CGSize(width: available, height: .greatestFiniteMagnitude)
    let full = ceil(measure.sizeThatFits(size).height)
    let cap = ceil(preview.font.lineHeight * CGFloat(previewLines))
    let overflow = !expanded && full > cap
    return (max(Self.rowHeight, (overflow ? cap : full) + 10), overflow)
  }

  func height(for width: CGFloat) -> CGFloat { layout(for: width).height }

  override func layoutSubviews() {
    super.layoutSubviews()
    let (height, overflow) = layout(for: bounds.width)
    onHeightChange?(height)
    guard !draft.isHidden else { return }
    preview.numberOfLines = overflow ? previewLines : 0
    let width = max(0, draft.bounds.width - 2 * inset - (overflow ? 30 : 0))
    let textHeight = ceil(preview.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    let top = max(0, (draft.bounds.height - textHeight) / 2 - SuggestionButton.titleLift)
    preview.frame = CGRect(x: inset, y: top, width: width, height: min(textHeight, draft.bounds.height))
    chevron.isHidden = !overflow
    chevron.frame = CGRect(x: draft.bounds.width - inset - 22, y: draft.bounds.midY - 11, width: 22, height: 22)
    draft.accessibilityHint = overflow ? "Shows the full reply." : "Inserts this draft for you to edit."
  }

  private func tapDraft() {
    guard !draft.isHidden, bounds.width > 4 * inset else { return }
    if !chevron.isHidden {
      expanded = true
      setNeedsLayout()
      return
    }
    // A tap during a resize must never insert text the user hasn't seen.
    let (height, overflow) = layout(for: bounds.width)
    guard bounds.height >= height, !overflow else { return }
    onReply?()
  }

  func show(reply: String?) {
    guard preview.text != reply else { return }
    draft.cancelTracking(with: nil)
    expanded = false
    preview.text = reply
    measure.text = reply
    draft.accessibilityLabel = reply
    draft.isHidden = reply == nil
    words.isHidden = reply != nil
    setNeedsLayout()
  }

  func update(_ next: TypingContext?) {
    guard context != next else { return }
    context = next
    pending?.cancel()
    guard let next, let word = next.word else {
      setWords([])
      return
    }
    if word.isEmpty {
      setWords(next.capitalized ? ["I", "The", "I’m"] : ["the", "to", "and"])
      return
    }
    setWords([word])
    // Let rapid taps settle before asking UIKit for dictionary results.
    pending = Task { [weak self] in
      try? await Task.sleep(nanoseconds: 90_000_000)
      guard !Task.isCancelled, let self else { return }
      let range = NSRange(location: 0, length: word.utf16.count)
      let completions = self.checker.completions(forPartialWordRange: range, in: word, language: "en_US") ?? []
      var options = [word]
      if word.count >= 3 && self.checker.rangeOfMisspelledWord(
        in: word, range: range, startingAt: 0, wrap: false, language: "en_US"
      ).location != NSNotFound {
        options += self.checker.guesses(forWordRange: range, in: word, language: "en_US") ?? []
      }
      for suggestion in completions where options.count < 3 && !options.contains(suggestion) {
        options.append(suggestion)
      }
      self.setWords(options)
    }
  }

  private func setWords(_ options: [String]) {
    for (index, item) in words.arrangedSubviews.enumerated() {
      guard let button = item as? UIButton else { continue }
      let title = index < options.count ? options[index] : nil
      guard title != button.currentTitle else { continue }
      button.cancelTracking(with: nil)
      UIView.performWithoutAnimation { button.setTitle(title, for: .normal) }
      button.isEnabled = title != nil
    }
  }
}
#endif
