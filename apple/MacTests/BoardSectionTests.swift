import TaskeniKit
import XCTest
@testable import Taskeni

/// The sidebar's board groups: Starred first (in star order), then categories, then the rest.
@MainActor
final class BoardSectionTests: XCTestCase {
    private func board(_ id: String, _ name: String, starred: Bool = false, star: Double? = nil, category: String? = nil) -> HomeData.BoardGlance {
        HomeData.BoardGlance(id: id, name: name, starred: starred, starOrder: star, category: category)
    }

    func testStarredFirstThenAllByName() {
        let s = BoardSection.sections([board("b", "Beta"), board("a", "Alpha", starred: true, star: 2), board("c", "Gamma", starred: true, star: 1)])
        XCTAssertEqual(s.map(\.id), ["starred", "all"])
        XCTAssertEqual(s[0].boards.map(\.id), ["c", "a"])
        XCTAssertEqual(s[1].boards.map(\.id), ["b"])
    }

    func testCategoriesThenOtherBoards() {
        let s = BoardSection.sections([board("a", "Ads", category: "Marketing"), board("w", "Web", category: "Product"), board("x", "Misc")])
        XCTAssertEqual(s.map(\.title), ["Marketing", "Product", "Other Boards"])
    }

    func testQueryFilters() {
        let s = BoardSection.sections([board("a", "Ads"), board("w", "Web")], query: "we")
        XCTAssertEqual(s.flatMap(\.boards).map(\.id), ["w"])
    }
}
