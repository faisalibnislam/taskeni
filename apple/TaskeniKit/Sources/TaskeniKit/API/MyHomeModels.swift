import Foundation

// GET /api/v1/home/mine (convex/mobile.ts → myHome): Home's cards about your own work, as the web's
// features/home/MyHome.jsx works them out. snake_case on the wire.

public struct MyHomeData: Decodable, Sendable, Equatable {
    public struct TaskRow: Decodable, Sendable, Equatable, Identifiable, Hashable {
        public var id: String
        public var key: String
        public var title: String
        public var boardId: String
        public var board: String
        public var list: String
        public var dueDate: String?
        public var dueTime: String?
        public var done: Bool
        public var completedAt: Double?
        public var updatedAt: Double?
        public var assigneeIds: [String]
    }

    public struct Day: Decodable, Sendable, Equatable, Identifiable {
        public var iso: String
        public var weekend: Bool
        public var tasks: [TaskRow]
        public var id: String { iso }
    }

    /// New for me: an update since your last visit to Home, or still unread.
    public struct Fresh: Decodable, Sendable, Equatable, Identifiable {
        public var id: String
        public var kind: String
        public var label: String
        public var text: String
        public var at: Double
        public var read: Bool
        public var actor: Person?
        public var task: TaskRow
        public var focus: String?
        public var date: Date { Date(timeIntervalSince1970: at / 1000) }
    }

    public struct Blocking: Decodable, Sendable, Equatable, Identifiable {
        public var task: TaskRow
        public var waiting: [TaskRow]
        public var id: String { task.id }
    }

    public struct Done: Decodable, Sendable, Equatable {
        public struct Week: Decodable, Sendable, Equatable { public var from: Double; public var n: Int }
        public var weeks: [Week]
        public var tasks: [TaskRow]
        public var count: Int
        public var usual: Int?
    }

    public struct Time: Decodable, Sendable, Equatable {
        public struct DayMin: Decodable, Sendable, Equatable, Identifiable { public var iso: String; public var min: Int; public var id: String { iso } }
        public struct BoardMin: Decodable, Sendable, Equatable, Identifiable {
            public var id: String
            public var name: String
            public var icon: String
            public var colorHex: String?
            public var min: Int
        }
        public var days: [DayMin]
        public var total: Int
        public var boards: [BoardMin]
        public var est: Int
        public var logged: Int
        public var estN: Int
    }

    public struct Board: Decodable, Sendable, Equatable, Identifiable {
        public var id: String
        public var name: String
        public var icon: String
        public var colorHex: String?
        public var status: String      // "risk" | "attention" | "good"
        public var open: Int
        public var mineOpen: Int
        public var mineOverdue: Int
    }

    public struct Follow: Decodable, Sendable, Equatable, Identifiable {
        public var id: String
        public var focus: String
        public var text: String
        public var at: Double
        public var who: Person?
        public var task: TaskRow
        public var date: Date { Date(timeIntervalSince1970: at / 1000) }
    }

    public var lastHomeAt: Double?
    public var week: [Day]
    public var overdue: [TaskRow]
    public var fresh: [Fresh]
    public var blocking: [Blocking]
    public var review: [TaskRow]
    public var done: Done
    public var time: Time
    public var boards: [Board]
    public var following: [Follow]
}
