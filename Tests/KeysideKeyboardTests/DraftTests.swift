import XCTest
@testable import KeysideKeyboard

final class DraftTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1000)
  private let document = UUID()

  private func draft(_ text: String = "See you soon", ttl: TimeInterval = 60) -> KeysideSuggestion {
    KeysideSuggestion(id: UUID(), text: text, expiresAt: now.addingTimeInterval(ttl))!
  }

  func testRejectsEmptyAndUnsafeText() {
    for value in ["", "  ", "a\nb", "a\rb", "a\tb", "a\u{2028}b", "a\0b", "a\u{202E}b"] {
      XCTAssertNil(KeysideSuggestion(id: UUID(), text: value, expiresAt: now))
    }
  }

  func testLengthLimitUsesUTF16() {
    let max = String(repeating: "🌱", count: 120)
    XCTAssertEqual(draft(max).text, max)
    XCTAssertNil(KeysideSuggestion(id: UUID(), text: max + "x", expiresAt: now))
  }

  func testEmptyFieldInsertsTrimmedDraft() {
    XCTAssertEqual(draft("  Hello  ").suffix(after: "", at: now), "Hello")
  }

  func testTypedPrefixIsPreserved() {
    let prefix = "see Y"
    XCTAssertEqual(prefix + (draft().suffix(after: prefix, at: now) ?? ""), "see You soon")
  }

  func testMismatchOrFinishedDraftHidesPreview() {
    for value in ["Send", "See you soon", "See you sooner"] {
      XCTAssertNil(draft().suffix(after: value, at: now))
    }
  }

  func testGraphemeBoundaries() {
    let text = draft("👩‍💻 café at 3")
    XCTAssertNil(text.suffix(after: "👩", at: now))
    XCTAssertEqual(text.suffix(after: "👩‍💻 cafe\u{301}", at: now), " at 3")
  }

  func testExpiredOrLongLivedOffersAreIgnored() {
    var session = DraftSession()
    session.reset(for: document)
    for ttl in [-1, 0, 301] {
      XCTAssertFalse(session.offer(draft(ttl: Double(ttl)), for: document, at: now))
    }
    XCTAssertTrue(session.offer(draft(ttl: 300), for: document, at: now))
  }

  func testRechecksExpiryOnTap() {
    var session = DraftSession()
    session.reset(for: document)
    XCTAssertTrue(session.offer(draft(), for: document, at: now))
    XCTAssertEqual(session.insertion(in: document, prefix: "See", at: now), " you soon")
    XCTAssertNil(session.insertion(in: document, prefix: "See", at: now.addingTimeInterval(60)))
  }

  func testNoInsertionWithMissingContextOrChangedDocument() {
    var session = DraftSession()
    session.reset(for: document)
    XCTAssertTrue(session.offer(draft(), for: document, at: now))
    XCTAssertNil(session.insertion(in: document, prefix: nil, at: now))
    XCTAssertNil(session.insertion(in: UUID(), prefix: "", at: now))
  }

  func testSwitchRejectsLateResultAndReplayedID() {
    var session = DraftSession()
    let first = draft()
    session.reset(for: document)
    XCTAssertTrue(session.offer(first, for: document, at: now))
    let next = UUID()
    session.reset(for: next)
    XCTAssertNil(session.draft)
    XCTAssertFalse(session.offer(draft(), for: document, at: now))
    XCTAssertFalse(session.offer(first, for: next, at: now))
    XCTAssertTrue(session.offer(draft(), for: next, at: now))
  }

  func testConsumedDraftStaysDismissed() {
    var session = DraftSession()
    let first = draft()
    session.reset(for: document)
    XCTAssertTrue(session.offer(first, for: document, at: now))
    session.reset(for: document)
    XCTAssertFalse(session.offer(first, for: document, at: now))
    XCTAssertNil(session.insertion(in: document, prefix: "", at: now))
  }
}
