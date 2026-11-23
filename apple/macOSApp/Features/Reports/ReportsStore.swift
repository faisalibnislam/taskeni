import CoreTransferable
import Foundation
import Observation
import TaskeniKit
import UniformTypeIdentifiers

/// One week's numbers from `reports:data` (convex/reports.ts).
struct ReportsWeek: Identifiable {
    let id: Int
    let start: String
    let end: String
    let completed: Int
    let median: Double?
    let p85: Double?
    let throughput: Int
    let overdue: Int
}

/// One column's average time from `reports:data` (`columns`): days completed tasks spent in a
/// list, in board order.
struct ReportsColumn: Identifiable, Hashable {
    let name: String
    let avgDays: Double
    let tasks: Int
    var id: String { name }
}

/// Reports, as on the web (src/app-view/features/reports/Reports.jsx): cycle time, throughput and
/// the overdue trend for the boards you can see, with the same filters and CSV downloads.
@MainActor
@Observable
final class ReportsStore {
    enum Chart: String, CaseIterable { case cycle = "Cycle time", throughput = "Throughput", columns = "Time in each column", overdue = "Overdue trend" }

    var weeks = 12 { didSet { if weeks != oldValue { reload() } } }
    var boardId: String? { didSet { if boardId != oldValue { label = nil; reload() } } }
    var assigneeId: String? { didSet { if assigneeId != oldValue { reload() } } }
    var label: String? { didSet { if label != oldValue { reload() } } }

    private(set) var rows: [ReportsWeek] = []
    private(set) var columns: [ReportsColumn] = []
    private(set) var taskCount = 0
    private(set) var truncated = false
    private(set) var loading = false
    private(set) var loaded = false
    private(set) var notInPlan = false
    private(set) var boards: [AData.Board] = []
    var error: String?

    private var now = Date().timeIntervalSince1970 * 1000
    private var request = 0
    private var isDemo: Bool {
        #if DEBUG
        AppState.shared.isDemo
        #else
        false
        #endif
    }

    /// Pro and Business include reports.
    static var planIncludesReports: Bool {
        guard let plan = AccountStore.shared.workspace?.plan else { return AccountStore.shared.workspace == nil }
        return plan == "pro" || plan == "business"
    }

    func start() async {
        #if DEBUG
        if isDemo {
            TeamDemo.seedPeople()
            boards = TeamDemo.boards.map { AData.Board(id: $0.id, name: $0.name, icon: $0.icon, color: $0.color, archived: false, listOrder: [], labels: ["Launch", "Design", "Copy"]) }
            await load()
            return
        }
        #endif
        if !Self.planIncludesReports { notInPlan = true; return }
        if boards.isEmpty, let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId,
           let core = try? await client.query("app:workspaceCore", ["wsId": .string(wsId)]) {
            boards = core["boards"].array.compactMap(AData.board).filter { !$0.archived }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        await load()
    }

    func refresh() async {
        now = Date().timeIntervalSince1970 * 1000
        await load()
    }

    private func reload() { Task { await load() } }

    func load() async {
        #if DEBUG
        if isDemo { demoLoad(); return }
        #endif
        guard !notInPlan, let client = AppState.shared.session.convex(), let wsId = AccountStore.shared.wsId else { return }
        request += 1
        let mine = request
        loading = true
        let args: [String: JSONValue] = [
            "wsId": .string(wsId), "weeks": .number(Double(weeks)), "now": .number(now),
            "boardId": boardId.map(JSONValue.string) ?? .null,
            "assigneeId": assigneeId.map(JSONValue.string) ?? .null,
            "label": label.map(JSONValue.string) ?? .null,
        ]
        do {
            let r = try await client.query("reports:data", args)
            guard mine == request else { return }
            let cycle = r["cycle"].array, through = r["throughput"].array, over = r["overdue"].array
            rows = r["weeks"].array.enumerated().map { i, w in
                ReportsWeek(id: i, start: w["start"].string ?? "", end: w["end"].string ?? "",
                            completed: cycle.indices.contains(i) ? cycle[i]["count"].int ?? 0 : 0,
                            median: cycle.indices.contains(i) ? cycle[i]["median"].double : nil,
                            p85: cycle.indices.contains(i) ? cycle[i]["p85"].double : nil,
                            throughput: through.indices.contains(i) ? through[i].int ?? 0 : 0,
                            overdue: over.indices.contains(i) ? over[i].int ?? 0 : 0)
            }
            columns = r["columns"].array.compactMap { c in
                guard let name = c["name"].string else { return nil }
                return ReportsColumn(name: name, avgDays: c["avgDays"].double ?? 0, tasks: c["tasks"].int ?? 0)
            }
            taskCount = r["tasks"].int ?? 0
            truncated = r["truncated"].bool == true
            error = nil
            loaded = true
        } catch {
            guard mine == request else { return }
            let text = errorText(error)
            // The server's refusal for plans without reports (never shown as is: it talks about upgrading).
            if text.contains("part of the Pro plan") { notInPlan = true } else { self.error = text }
        }
        if mine == request { loading = false }
    }

    var people: [AccountStore.Profile] { AccountStore.shared.members.filter { $0.deleted != true } }

    var labelNames: [String] {
        let source = boardId.map { id in boards.filter { $0.id == id } } ?? boards
        return Array(Set(source.flatMap(\.labels).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }))
            .sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    var scopeName: String { boardId.flatMap { id in boards.first { $0.id == id }?.name } ?? (boardId == nil ? "All boards" : "Board") }

    func csvRows(_ chart: Chart) -> [[String]] {
        func n(_ d: Double?) -> String { d.map { $0 == $0.rounded() ? String(Int($0)) : String($0) } ?? "" }
        switch chart {
        case .cycle:
            return [["Week start", "Week end", "Tasks completed", "Median days", "85th percentile days"]] + rows.map { [$0.start, $0.end, String($0.completed), n($0.median), n($0.p85)] }
        case .throughput:
            return [["Week start", "Week end", "Tasks completed"]] + rows.map { [$0.start, $0.end, String($0.throughput)] }
        case .columns:
            return [["Column", "Average days", "Tasks"]] + columns.map { [$0.name, n($0.avgDays), String($0.tasks)] }
        case .overdue:
            return [["Week start", "Week end", "Open overdue tasks at week end"]] + rows.map { [$0.start, $0.end, String($0.overdue)] }
        }
    }

    func csv(_ chart: Chart) -> ReportsCSV {
        ReportsCSV(name: "\(chart.rawValue) \(scopeName) \(weeks) weeks", rows: csvRows(chart))
    }

    #if DEBUG
    /// Sample weeks for `--demo-data`: steady completions, a dip, and overdue work coming down.
    private func demoLoad() {
        let today = AppState.shared.today
        let seed = (boardId?.count ?? 0) + (assigneeId?.count ?? 0) * 3 + (label?.count ?? 0) * 7
        let scale = boardId == nil && assigneeId == nil && label == nil ? 1.0 : 0.45
        rows = (0..<weeks).map { i in
            let end = DueText.add(-7 * (weeks - 1 - i), to: today)
            let wave = sin(Double(i + seed) * 0.9)
            let completed = max(0, Int(((9 + wave * 4 + Double(i % 3)) * scale).rounded()))
            let median = completed == 0 ? nil : max(0.5, ((3.2 - wave * 1.1 + Double(i % 4) * 0.3) * 10).rounded() / 10)
            return ReportsWeek(id: i, start: DueText.add(-6, to: end), end: end, completed: completed, median: median,
                               p85: median.map { (($0 * 2.1 + 1) * 10).rounded() / 10 }, throughput: completed,
                               overdue: max(0, Int(((Double(weeks - i) * 0.6 + 2 + wave) * scale).rounded())))
        }
        columns = [("To do", 2.4, 31), ("In progress", 3.8, 29), ("Review", 5.6, 22), ("Done", 0.2, 3)].map {
            ReportsColumn(name: $0.0, avgDays: (($0.1 / scale.squareRoot()) * 10).rounded() / 10, tasks: Int((Double($0.2) * scale).rounded()))
        }
        taskCount = Int(140 * scale)
        truncated = false
        error = nil
        loaded = true
    }
    #endif
}

/// A chart's numbers as a CSV file (RFC 4180 with a BOM, CRLF, and cells that start like a
/// formula escaped), written only when it's shared.
struct ReportsCSV: Transferable {
    let name: String
    let rows: [[String]]

    var fileName: String { name.replacing(/[^\w.-]+/, with: "-") + ".csv" }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { csv in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(csv.fileName)
            try Data(Self.make(csv.rows).utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
        .suggestedFileName { $0.fileName }
    }

    static func make(_ rows: [[String]]) -> String {
        "\u{FEFF}" + rows.map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func cell(_ raw: String) -> String {
        var s = raw
        if let f = s.first, "=+-@\t\r".contains(f), s.wholeMatch(of: /-\d+(\.\d+)?/) == nil { s = "'" + s }
        if s.contains(where: { "\",\r\n".contains($0) }) || s.hasPrefix(" ") || s.hasSuffix(" ") {
            s = "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }
}
