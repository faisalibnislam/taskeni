import Testing
@testable import TaskeniApp

struct DesignTokenTests {
    @Test func boardColourFallbackMatchesTheWeb() {
        // fallbackBoardColor in src/shared/boardColors.ts: FNV-1a over UTF-16 units.
        #expect(TKBoardColor.fnv1a("") == 0x811C9DC5)
        #expect(TKBoardColor.fnv1a("a") == 0xE40C292C)
    }

    @Test func everyWebIconParses() {
        for name in LucideIcons.markup.keys { #expect(TKIconCache.icon(name) != nil, "\(name)") }
    }

    @Test func pagePaddingFollowsTheWebBreakpoints() {
        #expect(TKSpace.pagePadX(width: 390) == 16)
        #expect(TKSpace.pagePadX(width: 820) == 24)
        #expect(TKSpace.pagePadX(width: 1180) == 32)
    }
}
