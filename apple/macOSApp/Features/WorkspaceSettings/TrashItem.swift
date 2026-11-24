import Foundation

/// A deleted task in Trash (`platform:trash`).
struct TrashItem: Codable, Identifiable, Hashable {
    var id: String
    var key: String
    var title: String
    var board: String
    var deletedAt: Double
    var deletedBy: String
    var purgeAt: Double
    var files: Int
}
