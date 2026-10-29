import Foundation

/// GET /api/v1/team: the Team screen (convex/mobile.ts → team). Owners and admins get everything;
/// members get only their own record (`manager == false`, the rest empty). Sections refer to tasks
/// by id; `tasks` holds each one once.
public struct TeamScreen: Decodable, Sendable, Equatable {
    public struct Person: Decodable, Sendable, Equatable, Identifiable, Hashable {
        public var id: String
        public var name: String
        public var color: String
        public var title: String?
        public var role: String
    }

    /// One person's track record over the period (src/shared/team.ts).
    public struct Record: Decodable, Sendable, Equatable, Identifiable {
        public var userId: String
        public var band: String          // "support" | "track" | "great" | "new"
        public var reason: String        // "83% on time · 2 overdue now"
        public var rate: Double?
        public var due: Int
        public var onTime: Int
        public var late: Int
        public var missed: Int
        public var overdueNow: Int
        public var open: Int
        public var done: Int
        public var estimated: Double
        public var logged: Double
        public var id: String { userId }
    }

    public struct TaskRow: Decodable, Sendable, Equatable, Identifiable, Hashable {
        public var id: String
        public var key: String
        public var title: String
        public var boardId: String
        public var list: String
        public var priority: String
        public var dueDate: String?
        public var assigneeIds: [String]
        public var done: Bool
        public var completedAt: Double?
    }

    public struct Board: Decodable, Sendable, Equatable, Identifiable {
        public var id: String
        public var name: String
        public var icon: String
        public var colorHex: String
        public var status: String        // "risk" | "attention" | "good"
        public var why: [String]
        public var open: Int
        public var overdue: Int
        public var doneRecent: Int
        public var unassigned: Int
        public var blocked: Int
        public var review: Int
    }

    public struct StandupRow: Decodable, Sendable, Equatable {
        public var userId: String
        public var done: [String]
        public var dueToday: [String]
        public var overdue: [String]
        public var blocked: [String]
        public var open: [String]
    }

    public struct Standup: Decodable, Sendable, Equatable {
        public var sinceLabel: String
        public var rows: [StandupRow]
    }

    public struct Day: Decodable, Sendable, Equatable, Identifiable {
        public var iso: String
        public var dow: String
        public var day: Int
        public var weekend: Bool
        public var tasks: [String]
        public var id: String { iso }
    }

    public struct Deadlines: Decodable, Sendable, Equatable {
        public var days: [Day]
        public var overdue: [String]
    }

    public struct Blocked: Decodable, Sendable, Equatable {
        public struct Ref: Decodable, Sendable, Equatable { public var key: String; public var title: String }
        public var task: String
        public var on: [Ref]
        public var since: Double
    }

    public struct Review: Decodable, Sendable, Equatable {
        public var task: String
        public var list: String
        public var days: Int
    }

    public struct Missing: Decodable, Sendable, Equatable {
        public var unassigned: [String]
        public var noDue: [String]
    }

    public var manager: Bool
    public var truncated: Bool
    public var days: Int
    public var today: String
    public var me: String
    public var aiOn: Bool
    public var people: [Person]
    public var records: [Record]
    public var tasks: [TaskRow]
    public var boards: [Board]
    public var standup: Standup
    public var deadlines: Deadlines
    public var blocked: [Blocked]
    public var review: [Review]
    public var missing: Missing
}

/// POST /api/v1/team/briefing: Keni AI's points; `refs` are person and board ids.
public struct TeamBriefing: Decodable, Sendable, Equatable {
    public struct Point: Decodable, Sendable, Equatable, Hashable {
        public var text: String
        public var refs: [String]
    }
    public var points: [Point]
}

/// A private 1:1 note (only its writer can read it).
public struct TeamNote: Decodable, Sendable, Equatable, Identifiable {
    public var id: String
    public var body: String
    public var createdAt: Double
    public var updatedAt: Double
}

public struct TeamNotesResponse: Decodable, Sendable { public var notes: [TeamNote] }
public struct NudgeResponse: Decodable, Sendable { public var to: [String] }
public struct IDResponse: Decodable, Sendable { public var id: String }

extension Endpoint {
    public static func team(days: Int, boards: [String]) -> Endpoint {
        var q = [URLQueryItem(name: "days", value: String(days))]
        if !boards.isEmpty { q.append(URLQueryItem(name: "boards", value: boards.joined(separator: ","))) }
        return Endpoint(method: "GET", path: ["team"], query: q, body: nil)
    }

    public static func teamBriefing(days: Int, boards: [String]) throws -> Endpoint {
        struct Body: Encodable { var days: Int; var boards: [String] }
        return Endpoint(method: "POST", path: ["team", "briefing"], query: [], body: try JSONCoding.encoder.encode(Body(days: days, boards: boards)))
    }

    public static func nudge(_ keyOrId: String) -> Endpoint {
        Endpoint(method: "POST", path: ["tasks", keyOrId, "nudge"], query: [], body: Data("{}".utf8))
    }

    public static func teamNotes(_ userId: String) -> Endpoint {
        Endpoint(method: "GET", path: ["team", "people", userId, "notes"], query: [], body: nil)
    }

    public static func addTeamNote(_ userId: String, body: String) throws -> Endpoint {
        Endpoint(method: "POST", path: ["team", "people", userId, "notes"], query: [], body: try JSONCoding.encoder.encode(["body": body]))
    }

    public static func updateTeamNote(_ id: String, body: String) throws -> Endpoint {
        Endpoint(method: "PATCH", path: ["team", "notes", id], query: [], body: try JSONCoding.encoder.encode(["body": body]))
    }

    public static func removeTeamNote(_ id: String) -> Endpoint {
        Endpoint(method: "DELETE", path: ["team", "notes", id], query: [], body: nil)
    }
}

extension TaskeniAPI {
    public func team(days: Int, boards: [String] = []) async throws -> TeamScreen { try await send(.team(days: days, boards: boards)) }
    public func teamBriefing(days: Int, boards: [String] = []) async throws -> TeamBriefing { try await send(try .teamBriefing(days: days, boards: boards)) }
    public func nudge(_ keyOrId: String) async throws -> NudgeResponse { try await send(.nudge(keyOrId)) }
    public func teamNotes(_ userId: String) async throws -> [TeamNote] { try await send(.teamNotes(userId), as: TeamNotesResponse.self).notes }
    public func addTeamNote(_ userId: String, body: String) async throws -> IDResponse { try await send(try .addTeamNote(userId, body: body)) }
    public func updateTeamNote(_ id: String, body: String) async throws -> OKResponse { try await send(try .updateTeamNote(id, body: body)) }
    public func removeTeamNote(_ id: String) async throws -> OKResponse { try await send(.removeTeamNote(id)) }
}
