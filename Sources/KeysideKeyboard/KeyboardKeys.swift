#if os(iOS)
import UIKit

final class KeyboardButton: UIButton {
  // Hit testing assigns the gaps to one key. Keep that touch valid on lift.
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    bounds.insetBy(dx: -30, dy: -8).contains(point)
  }

  var fill: UIColor = .clear { didSet { backgroundColor = fill } }
  override var isHighlighted: Bool {
    didSet { backgroundColor = isHighlighted ? .systemFill : fill }
  }
}

// Typing stays available offline and with Full Access off.
final class KeyboardKeys: UIStackView {
  enum Input { case text(String), delete }
  var onInput: ((Input) -> Void)?
  private enum Page { case letters, numbers, symbols }
  private var page = Page.letters
  private var shifted = false
  private var automaticShift = false
  private var deleteTimer: Timer?
  private var didRepeat = false
  private var letters: [UIButton] = []
  private weak var shiftKey: UIButton?
  private lazy var globe = key("")

  init(controller: UIInputViewController) {
    super.init(frame: .zero)
    axis = .vertical
    distribution = .fillEqually
    spacing = 11
    isLayoutMarginsRelativeArrangement = true
    directionalLayoutMargins = .init(top: 0, leading: 9, bottom: 7, trailing: 9)
    let width = globe.widthAnchor.constraint(equalToConstant: 44)
    width.priority = .defaultHigh
    width.isActive = true
    globe.setImage(UIImage(systemName: "globe"), for: .normal)
    globe.accessibilityLabel = "Next keyboard"
    globe.addTarget(controller, action: #selector(UIInputViewController.handleInputModeList(from:with:)),
                    for: .allTouchEvents)
    rebuild()
  }

  required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

  func updateGlobe(needed: Bool) {
    globe.isHidden = !needed
  }

  // Resolve a row first so the stagger between rows doesn't steal a tap.
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    guard bounds.contains(point), !isHidden, isUserInteractionEnabled else { return nil }
    let row = arrangedSubviews.min { abs($0.center.y - point.y) < abs($1.center.y - point.y) }
    func nearest(in view: UIView) -> UIView? {
      guard let stack = view as? UIStackView else { return view }
      let x = convert(point, to: stack).x
      func distance(_ rect: CGRect) -> CGFloat { max(0, rect.minX - x, x - rect.maxX) }
      let child = stack.arrangedSubviews.filter { !$0.isHidden }.min {
        distance($0.frame) < distance($1.frame)
      }
      return child.flatMap(nearest)
    }
    return row.flatMap(nearest)
  }

  func setCapitalization(_ enabled: Bool, reset: Bool = false) {
    guard reset || automaticShift != enabled else { return }
    automaticShift = enabled
    shifted = enabled
    updateCase()
  }

  func stopDeleting() {
    deleteTimer?.invalidate()
    deleteTimer = nil
  }

  private func startDeleting() {
    stopDeleting()
    didRepeat = false
    let timer = Timer(timeInterval: 0.085, repeats: true) { [weak self] timer in
      guard let self, self.window != nil else { timer.invalidate(); return }
      self.didRepeat = true
      self.onInput?(.delete)
    }
    timer.fireDate = Date(timeIntervalSinceNow: 0.38)
    RunLoop.main.add(timer, forMode: .common)
    deleteTimer = timer
  }

  private func rebuild() {
    stopDeleting()
    arrangedSubviews.forEach { $0.removeFromSuperview() }
    letters.removeAll()
    let rows: [String]
    switch page {
    case .letters: rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
    case .numbers: rows = ["1234567890", "-/:;()$&@\"", ".,?!'"]
    case .symbols: rows = ["[]{}#%^*+=", "_\\|~<>€£¥•", ".,?!'"]
    }

    addArrangedSubview(characterRow(rows[0]))
    let middle = characterRow(rows[1])
    if page == .letters {
      middle.isLayoutMarginsRelativeArrangement = true
      middle.directionalLayoutMargins = .init(top: 0, leading: 19, bottom: 0, trailing: 19)
    }
    addArrangedSubview(middle)

    let lower = row()
    lower.spacing = page == .letters ? 13 : 6
    let shift = key(page == .letters ? "" : (page == .numbers ? "#+=" : "123"))
    if page == .letters {
      shiftKey = shift
      shift.accessibilityLabel = "Shift"
      shift.setImage(UIImage(systemName: shifted ? "shift.fill" : "shift"), for: .normal)
      shift.addAction(UIAction { [weak self] _ in
        guard let self else { return }
        self.shifted.toggle()
        self.updateCase()
      }, for: .touchUpInside)
    } else {
      shift.addAction(changePage(page == .numbers ? .symbols : .numbers), for: .touchUpInside)
    }
    let delete = key("")
    delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
    delete.accessibilityLabel = "Delete"
    delete.addAction(UIAction { [weak self] _ in self?.startDeleting() }, for: .touchDown)
    delete.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      self.stopDeleting()
      if !self.didRepeat { self.onInput?(.delete) }
      self.didRepeat = false
    }, for: .touchUpInside)
    delete.addAction(UIAction { [weak self] _ in self?.stopDeleting() },
                     for: [.touchUpOutside, .touchCancel, .touchDragExit])
    for button in [shift, delete] {
      button.widthAnchor.constraint(equalToConstant: 44).isActive = true
    }
    lower.addArrangedSubview(shift)
    lower.addArrangedSubview(characterRow(rows[2]))
    lower.addArrangedSubview(delete)
    addArrangedSubview(lower)

    let bottom = row()
    let toggle = key(page == .letters ? "123" : "ABC")
    toggle.addAction(changePage(page == .letters ? .numbers : .letters), for: .touchUpInside)
    bottom.addArrangedSubview(toggle)
    bottom.addArrangedSubview(globe)
    let space = key("")
    space.accessibilityLabel = "space"
    space.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      self.onInput?(.text(" "))
      if self.page != .letters { self.show(.letters) }
    }, for: .touchUpInside)
    bottom.addArrangedSubview(space)
    let enter = key("")
    enter.setImage(UIImage(systemName: "return"), for: .normal)
    enter.accessibilityLabel = "return"
    enter.addAction(UIAction { [weak self] _ in self?.onInput?(.text("\n")) }, for: .touchUpInside)
    bottom.addArrangedSubview(enter)
    addArrangedSubview(bottom)
    // Balance the two sides of the space bar even when iOS supplies the globe.
    NSLayoutConstraint.activate([
      space.centerXAnchor.constraint(equalTo: bottom.centerXAnchor),
      enter.widthAnchor.constraint(equalToConstant: 94),
    ])
  }

  private func changePage(_ next: Page) -> UIAction {
    UIAction { [weak self] _ in self?.show(next) }
  }

  private func show(_ next: Page) {
    page = next
    shifted = automaticShift
    rebuild()
    updateCase()
  }

  private func row() -> UIStackView {
    let stack = UIStackView()
    stack.spacing = 6
    return stack
  }

  private func updateCase() {
    shiftKey?.setImage(UIImage(systemName: shifted ? "shift.fill" : "shift"), for: .normal)
    for button in letters {
      let title = button.title(for: .normal)
      button.setTitle(shifted ? title?.uppercased() : title?.lowercased(), for: .normal)
    }
  }

  private func characterRow(_ characters: String) -> UIStackView {
    let stack = row()
    stack.distribution = .fillEqually
    for character in characters {
      let button = key(String(character))
      if page == .letters { letters.append(button) }
      button.addAction(UIAction { [weak self, weak button] _ in
        guard let self, let text = button?.title(for: .normal) else { return }
        if self.shifted && !self.automaticShift {
          self.shifted = false
          self.updateCase()
        }
        self.onInput?(.text(text))
      }, for: .touchUpInside)
      stack.addArrangedSubview(button)
    }
    return stack
  }

  private static let keyFill = UIColor { traits in
    traits.userInterfaceStyle == .dark ? UIColor(white: 0.24, alpha: 1) : .white
  }

  private func key(_ title: String) -> UIButton {
    let button = KeyboardButton(type: .custom)
    button.setTitle(title, for: .normal)
    button.tintColor = .label
    button.setTitleColor(.label, for: .normal)
    button.titleLabel?.font = .systemFont(ofSize: title.count == 1 ? 24 : 18)
    button.setPreferredSymbolConfiguration(.init(pointSize: 17), forImageIn: .normal)
    button.layer.cornerRadius = 8
    button.layer.cornerCurve = .continuous
    button.fill = Self.keyFill
    return button
  }
}
#endif
