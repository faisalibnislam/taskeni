import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// The board's files: print (an ink-friendly Board or List rendering through `NSPrintOperation`),
/// CSV and JSON export through a save panel, and CSV import through an open panel.
@MainActor
enum BoardFiles {
    // MARK: print

    static func print(_ model: BoardModel) {
        let asBoard = model.view == .board
        let content = BoardPrintView(model: model, asBoard: asBoard)
            .environment(\.colorScheme, .light)
        let host = NSHostingView(rootView: content)
        let width: CGFloat = asBoard ? max(760, CGFloat(model.lists.count) * 200 + 40) : 760
        host.frame = NSRect(x: 0, y: 0, width: width, height: 100)
        let height = host.fittingSize.height
        host.frame = NSRect(x: 0, y: 0, width: width, height: max(height, 100))
        let info = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo()
        info.orientation = asBoard && model.lists.count > 3 ? .landscape : .portrait
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.topMargin = 36; info.bottomMargin = 36; info.leftMargin = 32; info.rightMargin = 32
        let op = NSPrintOperation(view: host, printInfo: info)
        op.jobTitle = model.name
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        if let window = NSApp.keyWindow {
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            op.run()
        }
    }

    // MARK: export

    static func exportCSV(_ model: BoardModel) {
        save(name: "\(fileName(model.name)).csv", type: .commaSeparatedText, data: Data(model.csv().utf8))
    }

    static func exportJSON(_ model: BoardModel) {
        Task {
            do {
                let r = try await model.extras.exportJSON()
                if let json = r.json {
                    save(name: "\(fileName(r.name)).json", type: .json, data: Data(json.utf8))
                } else if let url = r.url {
                    Platform.open(url)
                }
            } catch {
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't export. \(AppState.shared.message(for: error))"), isError: true)
            }
        }
    }

    private static func fileName(_ s: String) -> String {
        let cleaned = s.components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>")).joined(separator: "-")
        return "\(cleaned) \(QuickAdd.today())"
    }

    private static func save(name: String, type: UTType, data: Data) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.allowedContentTypes = [type]
        panel.canCreateDirectories = true
        let done: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try data.write(to: url, options: .atomic)
                AppState.shared.toast = ToastMessage(text: String(localized: "Exported \(url.lastPathComponent)"), icon: "download")
            } catch {
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't save the file. \(error.localizedDescription)"), isError: true)
            }
        }
        if let w = NSApp.keyWindow { panel.beginSheetModal(for: w, completionHandler: done) } else { done(panel.runModal()) }
    }

    // MARK: import

    static func importCSV(_ model: BoardModel) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a CSV with a Title column. List, Due, Priority, Assignees, Labels and Description are read too.")
        panel.prompt = String(localized: "Import")
        let done: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let text = (try? String(contentsOf: url, encoding: .utf8)) ?? (try? String(contentsOf: url, encoding: .isoLatin1)) else {
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't read that file."), isError: true)
                return
            }
            Task { _ = await model.importCSV(text) }
        }
        if let w = NSApp.keyWindow { panel.beginSheetModal(for: w, completionHandler: done) } else { done(panel.runModal()) }
    }
}

/// What prints: black on white, hairlines, no fills — the Board as columns or a List by list,
/// with the current filters and the date.
struct BoardPrintView: View {
    let model: BoardModel
    let asBoard: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.name).font(.title2.weight(.semibold))
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
            if asBoard {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(model.lists) { list in
                        let tasks = model.tasks(in: list.id)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(list.name) (\(tasks.count))").font(.body.weight(.semibold))
                            ForEach(tasks) { t in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(t.title).font(.callout).strikethrough(t.done)
                                    meta(t)
                                }
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.black.opacity(0.35), lineWidth: 0.5) }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }
            } else {
                ForEach(model.listGroups(), id: \.list.id) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(group.list.name) (\(group.tasks.count))").font(.body.weight(.semibold)).padding(.top, 4)
                        ForEach(group.tasks) { t in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(t.done ? "☑" : "☐")
                                Text(t.key).font(.subheadline.monospacedDigit()).frame(width: 60, alignment: .leading)
                                Text(t.title).font(.callout).strikethrough(t.done)
                                Spacer()
                                meta(t)
                            }
                            .padding(.vertical, 2)
                            .overlay(alignment: .bottom) { Rectangle().fill(.black.opacity(0.15)).frame(height: 0.5) }
                        }
                    }
                }
            }
        }
        .foregroundStyle(.black)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(.white)
    }

    private var subtitle: String {
        var parts = [DueText.label(model.store.today, today: model.store.today) + " " + (DueText.date(model.store.today)?.formatted(date: .long, time: .omitted) ?? "")]
        parts.append(String(localized: "\(model.derived.shown.count) tasks"))
        let chips = BoardFilterChip.all(model).map(\.title)
        if !chips.isEmpty { parts.append(String(localized: "Filtered: \(chips.joined(separator: ", "))")) }
        if !model.search.isEmpty { parts.append(String(localized: "Search: \(model.search)")) }
        return parts.joined(separator: " · ")
    }

    private func meta(_ t: BoardTask) -> some View {
        let store = model.store
        var bits: [String] = []
        if let d = t.dueDate { bits.append(DueText.label(d, today: store.today)) }
        if t.priority != "none" { bits.append(Palette.priority(t.priority).label) }
        let people = store.people(t.assigneeIds).map(\.firstName)
        if !people.isEmpty { bits.append(people.joined(separator: ", ")) }
        let labels = store.labels(t.labelIds).map(\.name)
        if !labels.isEmpty { bits.append(labels.joined(separator: ", ")) }
        return Text(bits.joined(separator: " · ")).font(.subheadline).foregroundStyle(.black.opacity(0.7))
    }
}
