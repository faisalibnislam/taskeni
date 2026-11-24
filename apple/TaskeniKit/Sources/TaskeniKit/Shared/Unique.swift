import Foundation

extension Sequence where Element: Identifiable {
    /// The elements with each id kept once (the first one wins), in order. SwiftUI lists and
    /// tab bars trap or misbehave on repeated ids, and real data can repeat a row.
    public func uniquedByID() -> [Element] {
        var seen = Set<Element.ID>()
        return filter { seen.insert($0.id).inserted }
    }
}

extension Double {
    /// This number as an Int when it's finite and in range (rounded toward zero), else nil.
    /// `Int(_:)` on NaN, infinity or a huge value traps.
    public var safeInt: Int? {
        guard isFinite, abs(self) < 9_000_000_000_000_000 else { return nil }
        return Int(self)
    }
}
