import AppKit
import XCTest
@testable import Taskeni

/// The board's drag, drop and clipboard payloads, and how a card shows selection, focus and drags.
@MainActor
final class BoardTransferTests: XCTestCase {
    private let item = TaskDragItem(id: "t1", key: "TSK-12", title: "Write the brief", boardId: "b1",
                                    url: URL(string: "https://taskeni.app/b/b1/t/t1")!)

    private func load(_ provider: NSItemProvider) async throws -> TaskClip {
        try await withCheckedThrowingContinuation { done in
            _ = provider.loadTransferable(type: TaskClip.self) { done.resume(with: $0) }
        }
    }

    // MARK: payloads

    func testACardArrivesAsATaskNotAsItsText() async throws {
        let provider = NSItemProvider()
        let dragged = item
        provider.register(dragged)
        let clip = try await load(provider)
        XCTAssertEqual(clip.task, dragged, "a card dropped on the window or pasted is the task, so it never becomes Quick Add text")
    }

    func testTextAndLinksFromOtherApps() async throws {
        let text = try await load(NSItemProvider(object: "Book the venue" as NSString))
        guard case .text(let s) = text else { return XCTFail("expected text, got \(text)") }
        XCTAssertEqual(s, "Book the venue")
        let link = try await load(NSItemProvider(object: URL(string: "https://example.com/brief")! as NSURL))
        guard case .url(let u) = link else { return XCTFail("expected a link, got \(link)") }
        XCTAssertEqual(u.absoluteString, "https://example.com/brief")
    }

    func testPlainTextForOtherApps() {
        XCTAssertEqual(item.plainText, "TSK-12 Write the brief — https://taskeni.app/b/b1/t/t1")
    }

    // MARK: how a card looks

    func testAClickedCardIsSelectedWithoutAFocusRing() {
        let marks = BoardMarks(focused: "a", selection: [], ring: true)
        XCTAssertEqual(marks.look("a"), CardLook(selected: true))
        XCTAssertEqual(marks.look("b"), CardLook())
    }

    func testTheKeyboardCardInASelectionGetsTheRingOnlyWithKeyboardFocus() {
        let focused = BoardMarks(focused: "c", selection: ["a", "b"], ring: true)
        XCTAssertEqual(focused.look("a"), CardLook(selected: true))
        XCTAssertEqual(focused.look("c"), CardLook(ring: true), "the arrows' card, not selected: ring only")
        let unfocused = BoardMarks(focused: "c", selection: ["a", "b"], ring: false)
        XCTAssertEqual(unfocused.look("c"), CardLook())
    }

    func testDraggedCardsDimAndTheInsertionLineSitsOnOneCard() {
        let marks = BoardMarks(focused: nil, selection: [], ring: false, dragging: ["a"], marker: .init(id: "b", after: true), flashed: "c")
        XCTAssertTrue(marks.look("a").dimmed)
        XCTAssertEqual(marks.look("b").marker, .bottom)
        XCTAssertNil(marks.look("a").marker)
        XCTAssertTrue(marks.look("c").flashed)
    }

    func testTrashAsksOnlyForManyTasks() {
        XCTAssertEqual(BoardModel.confirmDeleteAt, 5)
    }
}
