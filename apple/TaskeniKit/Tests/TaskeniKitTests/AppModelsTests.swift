import Foundation
import Testing
@testable import TaskeniKit

@Suite("App endpoints")
struct AppModelsTests {
    @Test func decodesHome() throws {
        let json = """
        {"today":"2026-10-15","workspace":{"id":"ws_a","name":"Team","role":"member","plan":"free"},
         "me":{"id":"u1","name":"Priya Shah","color":"teal","avatar":null,"email":"p@x.test"},
         "counts":{"overdue":1,"today":1,"upcoming":0,"later":2,"done_today":3},
         "overdue":[{"id":"t1","key":"TSK-1","title":"Late","board":"Sprint","board_id":"b1","list":"To do","list_id":"l1","assignees":["Priya"],"priority":"high","labels":["Bug"],"due_date":"2026-10-01","due_time":null,"done":false,"url":"https://app.taskeni.app/b/b1/t/t1"}],
         "due_today":[],"upcoming":[],"later":[],
         "boards":[{"id":"b1","name":"Sprint","icon":"columns-3","private":false,"starred":true,"open":3,"done":1,"overdue":1}],
         "unread":4}
        """
        let home = try JSONCoding.decoder.decode(HomeData.self, from: Data(json.utf8))
        #expect(home.counts.doneToday == 3)
        #expect(home.overdue.first?.boardId == "b1")
        #expect(home.boards.first?.progress == 0.25)
        #expect(home.unread == 4)
    }

    @Test func decodesTaskDetail() throws {
        let json = """
        {"id":"t1","key":"TSK-1","title":"Ship","board":"Sprint","board_id":"b1","list":"To do","list_id":"l1","assignees":[],"priority":"none","labels":[],"due_date":null,"due_time":null,"done":false,"url":null,
         "description":"","start_date":null,"created_at":1,"created_by":"Dana","people":[{"id":"u1","name":"Dana Fisk","color":"orange","avatar":null}],
         "label_tags":[{"id":"lb","name":"Bug","tone":"danger"}],"checklists":[{"id":"cl","title":"Steps","items":[{"id":"ci","text":"Write","done":true}]}],
         "subtasks":[],"blocked_by":[{"id":"t2","key":"TSK-2","title":"API","done":false}],"parent":null,"estimate_minutes":90,"tracked_minutes":30,
         "timer":null,"files":[],"comments":[{"id":"c1","author":{"id":"u1","name":"Dana Fisk","color":"orange","avatar":null},"body":"Hi","at":1760000000000,"edited":false,"mine":false}],
         "activity":[{"who":"Dana","text":"created this","at":1}],"can_edit":true}
        """
        let d = try JSONCoding.decoder.decode(TaskDetail.self, from: Data(json.utf8))
        #expect(d.checklists.first?.items.first?.done == true)
        #expect(d.blockedBy.first?.key == "TSK-2")
        #expect(d.people.first?.initials == "DF")
        #expect(d.comments.first?.date.timeIntervalSince1970 == 1_760_000_000)
    }

    @Test func editSendsOnlyChangesAndNullForClear() throws {
        var edit = TaskEdit()
        edit.dueDate = .clear
        edit.priority = .set("high")
        let body = try #require(try Endpoint.editTask("TSK-1", edit).body)
        let obj = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(obj.keys.sorted() == ["due_date", "priority"])
        #expect(obj["due_date"] is NSNull)
        #expect(obj["priority"] as? String == "high")
        #expect(TaskEdit().isEmpty)
    }

    @Test func embedFlagMarksThePage() {
        let s = NativeBridge.bootstrapScript(platform: .ios, deviceId: "d", deviceName: "Phone", linkedWorkspaceId: nil, embed: true)
        #expect(s.contains("data-native-embed"))
        #expect(!NativeBridge.bootstrapScript(platform: .ios, deviceId: "d", deviceName: "Phone", linkedWorkspaceId: nil).contains("data-native-embed"))
    }
}
