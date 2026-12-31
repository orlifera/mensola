import XCTest

final class CoreTests: XCTestCase {
    func folder() -> URL { let u = FileManager.default.temporaryDirectory.appendingPathComponent("m-" + UUID().uuidString); try! FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }

    func testNextBeat() {
        func t(_ s: Double) -> Date { Date(timeIntervalSince1970: s) }
        XCTAssertEqual(t(125).next(every: 60), t(180)); XCTAssertEqual(t(180).next(every: 60), t(240), "on the minute, the next one"); XCTAssertEqual(t(7.25).next(every: 1), t(8))
    }
    func testCalculator() throws {
        for (s, v) in [("2+3*4", 14), ("(120+35)*1.22", 189.1), ("-2^2", -4), ("2^3^2", 512), ("10%*50", 5), ("1,5+1", 2.5), ("0.1+0.2", 0.3), ("2e3", 2000), ("6÷2×3", 9)] { XCTAssertEqual(try Calculator.run(s), v, s) }
        for s in ["2+", "1/0", "alert(1)", "(2", "", ".", String(repeating: "(", count: 5000)] { XCTAssertThrowsError(try Calculator.run(s), s) }
    }
    func testUnits() { XCTAssertEqual(Units.convert("Temperature", 212, "°F", "°C")!, 100, accuracy: 1e-9); XCTAssertEqual(Units.convert("Length", 1, "mi", "km")!, 1.609344, accuracy: 1e-12); XCTAssertNil(Units.convert("Length", 1, "kg", "m")) }
    func testJSONPath() throws {
        let j = try JSONDecoder().decode(JSON.self, from: Data(#"{"a":[{"b":"12.5"}],"t":true}"#.utf8))
        XCTAssertEqual(try j.pick("a[0].b"), 12.5); XCTAssertThrowsError(try j.pick("x.y")); XCTAssertThrowsError(try j.pick("a[7].b")); XCTAssertThrowsError(try j.pick("t")); XCTAssertThrowsError(try j.pick(""))
    }

    // MARK: Saved data

    static let old = #"""
    {"version":1,"theme":"dark","size":1,"edge":"left","align":"center","display":"primary","autohide":false,"active":"p1","profiles":[
     {"id":"p1","name":"Everyday","widgets":[{"id":"w1","type":"clock","cfg":{"zones":["Asia/Tokyo"]}},{"id":"w2","type":"something-new","cfg":{"deep":{"x":[1,true,null]}}},{"id":"w3","type":"todos","size":"wide","cfg":{}}]}],
     "data":{"usage":{"2026-12-24":{"/A.app":60}},"todos":[{"id":"t1","text":"Milk","done":false}],"note":"hi","files":["/a"],"colors":[],"focus":{"minutes":25,"left":900,"running":false,"endsAt":1766700000123,"done":2,"day":"2026-12-24"},"water":{"goal":8,"glasses":3,"every":0,"day":"2026-12-24","last":0}}}
    """#
    func testImportsOldFileAndLeavesItAlone() throws {
        let f = folder(), old = f.appendingPathComponent("mensola.json"); try Data(Self.old.utf8).write(to: old)
        let s = Store(folder: f)
        XCTAssertEqual(s.state.theme, "dark"); XCTAssertEqual(s.state.edge, .left); XCTAssertTrue(s.state.fullscreenHide, "a missing setting reads as on")
        XCTAssertEqual(s.state.data.todos.map(\.text), ["Milk"]); XCTAssertEqual(s.state.data.focus.endsAt, 1766700000123)
        XCTAssertEqual(Store(folder: f).state, s.state); XCTAssertTrue(FileManager.default.fileExists(atPath: f.appendingPathComponent("state.json").path), "saved at once")
        s.update { $0.data.note = "changed" }; s.flush()
        XCTAssertEqual(try String(contentsOf: old, encoding: .utf8), Self.old)
        try Data("{}".utf8).write(to: old) // imported once: later edits to the old file change nothing
        let r = Store(folder: f); XCTAssertEqual(r.state.data.note, "changed"); XCTAssertEqual(r.widget("w2")?.cfg["deep"]["x"], .array([.number(1), .bool(true), .null])); XCTAssertEqual(r.state, s.state)
    }
    func testDamagedFileIsKept() throws {
        let f = folder(); try Data("{bad".utf8).write(to: f.appendingPathComponent("state.json"))
        XCTAssertFalse(Store(folder: f).state.profiles.isEmpty); XCTAssertTrue(FileManager.default.fileExists(atPath: f.appendingPathComponent("state.json.damaged").path))
    }
    func testOneBadFieldDoesNotLoseTheRest() throws {
        let s = try JSONDecoder().decode(AppState.self, from: Data(#"{"theme":5,"edge":"middle","profiles":[{"id":"a","name":"A","widgets":[{"nope":1},{"id":"w","type":"clock"}]}],"data":{"todos":"x","note":"keep"}}"#.utf8))
        XCTAssertEqual(s.theme, "system"); XCTAssertEqual(s.edge, .bottom); XCTAssertEqual(s.profile.widgets.map(\.id), ["w"]); XCTAssertEqual(s.data.note, "keep"); XCTAssertEqual(s.active, "a")
    }
    func testArrange() throws {
        let f = folder(); try Data(Self.old.utf8).write(to: f.appendingPathComponent("mensola.json")); let s = Store(folder: f), ids = { s.profile.widgets.map(\.id) }
        s.arrange("w1", beside: "w3", after: true); XCTAssertEqual(ids(), ["w2", "w3", "w1"]); s.arrange("w1", beside: "w2", after: false); XCTAssertEqual(ids(), ["w1", "w2", "w3"])
        s.arrange("w1", beside: "gone", after: true); XCTAssertEqual(ids(), ["w1", "w2", "w3"]); s.flush(); XCTAssertEqual(Store(folder: f).profile.widgets.map(\.id), ["w1", "w2", "w3"])
        s.deleteProfile("p1"); XCTAssertEqual(s.state.profiles.count, 1, "the last profile stays")
    }
    func testUsage() {
        var u = Usage.add(["2026-12-10": ["/A.app": 500], "2026-12-24": ["/A.app": 60]], day: "2026-12-25", ["/A.app": 5, "/B.app": 10])
        XCTAssertEqual(u, ["2026-12-24": ["/A.app": 60], "2026-12-25": ["/A.app": 5, "/B.app": 10]]); XCTAssertEqual(Usage.ranked(u).map(\.path), ["/A.app", "/B.app"])
        u = Usage.add(u, day: "2026-12-25", ["/B.app": 5]); XCTAssertEqual(u["2026-12-25"]?["/B.app"], 15)
        XCTAssertEqual(Set(Usage.add(u, day: "2026-12-31", [:]).keys), ["2026-12-25", "2026-12-31"]); XCTAssertEqual(Set(Usage.add(u, day: "2027-1-1", [:]).keys), ["2027-1-1"])
    }
    /// Lanterna (github.com/orlifera/lanterna) reads the focus timer from state.json, so these names and the milliseconds have to stay.
    func testFocusFormatForLanterna() throws {
        let f = folder(), s = Store(folder: f); s.update { $0.data.focus.running = true; $0.data.focus.endsAt = 1766700000123 }; s.flush()
        let all = try JSONSerialization.jsonObject(with: Data(contentsOf: f.appendingPathComponent("state.json"))) as? [String: Any], focus = (all?["data"] as? [String: Any])?["focus"] as? [String: Any]
        XCTAssertEqual(focus?["running"] as? Bool, true); XCTAssertEqual(focus?["endsAt"] as? Double, 1766700000123)
    }
    func testWaterReminder() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; let noon = c.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 12))!
        var w = Water(); XCTAssertFalse(w.reminderDue(noon, calendar: c)); w.every = 60; w.last = noon.ms - 61 * 60000; XCTAssertTrue(w.reminderDue(noon, calendar: c))
        XCTAssertFalse(w.reminderDue(noon.addingTimeInterval(9 * 3600), calendar: c)); w.glasses = 8; XCTAssertFalse(w.reminderDue(noon, calendar: c))
    }

    func testWidgetsAreAddedChangedAndRemoved() throws {
        let f = folder(), s = Store(folder: f); var told = 0; s.onChange.append { told += 1 }
        s.add("dice"); let id = try XCTUnwrap(s.profile.widgets.last).id; XCTAssertTrue(s.uses("dice")); XCTAssertFalse(s.uses("nothing"))
        s.set(id, ["sides": .number(20)]); XCTAssertEqual(s.widget(id)?.cfg["sides"], .number(20)); XCTAssertEqual(told, 2)
        s.set("gone", ["sides": .number(6)]); s.set(id, ["sides": .number(20)]); XCTAssertEqual(told, 2, "nothing changed, so nobody is told")
        let other = s.state.profiles[1]; s.set(other.widgets[0].id, ["x": .bool(true)]); XCTAssertEqual(s.state.profiles[1].widgets[0].cfg["x"], .bool(true), "also on a profile that is not in view")
        s.remove(id); XCTAssertNil(s.widget(id))
        let first = s.state.active; s.deleteProfile(first); XCTAssertEqual(s.state.active, other.id, "the next profile takes over"); XCTAssertEqual(s.state.profiles.map(\.id), [other.id])
        s.update { $0.active = "gone" }; XCTAssertEqual(s.profile.id, other.id)
    }
    func testChangesSaveThemselves() {
        let f = folder(), s = Store(folder: f); s.update { $0.data.note = "a" }; s.update { $0.data.note = "b" }; XCTAssertEqual(Store(folder: f).state.data.note, "", "not on every letter")
        let end = Date.now.addingTimeInterval(10); while Store(folder: f).state.data.note != "b", Date.now < end { RunLoop.main.run(until: .now.addingTimeInterval(0.05)) }
        XCTAssertEqual(Store(folder: f).state.data.note, "b")
    }
    func testFocusCountsDown() {
        var f = Focus(); f.left = 90; XCTAssertEqual(f.remaining(), 90, "paused"); let now = Date(timeIntervalSince1970: 1000); f.running = true; f.endsAt = 1_060_500
        XCTAssertEqual(f.remaining(now), 61); XCTAssertEqual(f.remaining(now.addingTimeInterval(100)), 0)
    }
    func testSmallParts() {
        let a = Todo("Milk"), b = Todo("Milk"); XCTAssertNotEqual(a.id, b.id); XCTAssertFalse(a.done)
        XCTAssertEqual(Edge.allCases.filter(\.isSide), [.left, .right])
        XCTAssertEqual(Set(Usage.add(["junk": ["/A.app": 5], "2026-12-25": [:]], day: "2026-12-25", [:]).keys), ["2026-12-25"])
        for g in Units.groups { XCTAssertEqual(Units.names(g.name), g.units.map(\.name)); for u in Units.names(g.name) { XCTAssertEqual(Units.convert(g.name, 5, u, u)!, 5, accuracy: 1e-9, u) } }; XCTAssertEqual(Units.names("Colour"), [])
        var j = JSON.null; j["a"] = .number(1); j["b"] = .bool(true); XCTAssertEqual(j, .object(["a": .number(1), "b": .bool(true)]))
    }

    // MARK: Placement

    func testPlacement() {
        let room = CGRect(x: 0, y: 70, width: 1000, height: 700), size = CGSize(width: 400, height: 80)
        XCTAssertEqual(Placement.bar(size, in: room, edge: .bottom, align: .center), CGRect(x: 300, y: 82, width: 400, height: 80))
        XCTAssertEqual(Placement.bar(size, in: room, edge: .top, align: .end), CGRect(x: 588, y: 678, width: 400, height: 80))
        XCTAssertEqual(Placement.bar(CGSize(width: 80, height: 300), in: room, edge: .left, align: .start), CGRect(x: 12, y: 458, width: 80, height: 300))
        XCTAssertEqual(Placement.bar(CGSize(width: 5000, height: 80), in: room, edge: .bottom, align: .center).width, 976)
        for e in Edge.allCases { for a in Align.allCases { let b = Placement.bar(size, in: room, edge: e, align: a); XCTAssertTrue(room.contains(b))
            for x in [b.minX, b.maxX - 50] { XCTAssertTrue(room.contains(Placement.card(CGSize(width: 312, height: 300), tile: CGRect(x: x, y: b.minY, width: 50, height: 50), bar: b, in: room, edge: e)), "\(e) \(a)") } } }
    }
    func testSlideAwayEdge() {
        let s = CGRect(x: 0, y: 0, width: 1000, height: 800), b = CGRect(x: 300, y: 82, width: 400, height: 80)
        XCTAssertTrue(Placement.touches(CGPoint(x: 500, y: 0), bar: b, screen: s, edge: .bottom)); XCTAssertFalse(Placement.touches(CGPoint(x: 100, y: 0), bar: b, screen: s, edge: .bottom)); XCTAssertFalse(Placement.touches(CGPoint(x: 500, y: 40), bar: b, screen: s, edge: .bottom))
        XCTAssertLessThanOrEqual(Placement.away(b, screen: s, edge: .bottom).maxY, 0)
    }
    func testSlideAwayOnEveryEdge() {
        let s = CGRect(x: 0, y: 0, width: 1000, height: 800)
        for (edge, bar, at) in [(Edge.top, CGRect(x: 300, y: 700, width: 400, height: 80), CGPoint(x: 500, y: 799)), (.left, CGRect(x: 12, y: 200, width: 80, height: 400), CGPoint(x: 1, y: 300)), (.right, CGRect(x: 908, y: 200, width: 80, height: 400), CGPoint(x: 999, y: 300))] {
            XCTAssertTrue(Placement.touches(at, bar: bar, screen: s, edge: edge), "\(edge)"); XCTAssertFalse(Placement.touches(CGPoint(x: 500, y: 400), bar: bar, screen: s, edge: edge)); XCTAssertFalse(Placement.touches(CGPoint(x: at.x, y: edge == .top ? 760 : 700), bar: bar, screen: s, edge: edge), "beside the bar \(edge)")
            XCTAssertFalse(Placement.away(bar, screen: s, edge: edge).intersects(s), "\(edge)")
        }
        XCTAssertFalse(Placement.touches(CGPoint(x: 500, y: -50), bar: s, screen: s, edge: .bottom), "on another display")
    }
    func testFullScreen() { for (o, v) in [(0, false), (1029, true), (5, false), (10, true), (2, false)] as [(UInt, Bool)] { XCTAssertEqual(FullScreen.isOn(o), v) } }
    func testSecrets() { XCTAssertTrue(Secret.isMarked(["public.utf8-plain-text", "org.nspasteboard.ConcealedType"])); XCTAssertTrue(Secret.isMarked(nil)); XCTAssertFalse(Secret.isMarked(["public.utf8-plain-text"])) }

    // MARK: Calendar

    func ics(_ events: [String]...) -> String { (["BEGIN:VCALENDAR", "VERSION:2.0"] + events.flatMap { ["BEGIN:VEVENT"] + $0 + ["END:VEVENT"] } + ["END:VCALENDAR"]).joined(separator: "\r\n") }
    func at(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
    func testCalendar() {
        let t = ics(["UID:1", "DTSTART:20260105T090000Z", "DTEND:20260105T093000Z", "RRULE:FREQ=WEEKLY", "SUMMARY:Standup"], ["UID:2", "DTSTART:20260107T120000Z", "DTEND:20260107T130000Z", "SUMMARY:Lunch"], ["UID:3", "DTSTART:20250107T120000Z", "DTEND:20250107T130000Z", "SUMMARY:Old"])
        let e = ICS.upcoming(t, from: at("2026-01-05T00:00:00Z")); XCTAssertEqual(e.map(\.title), ["Standup", "Lunch", "Standup"]); XCTAssertEqual(e[2].start, at("2026-01-12T09:00:00Z")); XCTAssertEqual(e[0].end.timeIntervalSince(e[0].start), 1800)
    }
    func testCalendarExceptions() {
        let t = ics(["UID:1", "DTSTART;TZID=Europe/Rome:20260105T090000", "DURATION:PT1H", "RRULE:FREQ=DAILY;COUNT=5", "EXDATE;TZID=Europe/Rome:20260106T090000", "SUMMARY:Call\\, long", " er name", "BEGIN:VALARM", "SUMMARY:Alarm", "DURATION:PT5M", "END:VALARM"],
                    ["UID:1", "RECURRENCE-ID;TZID=Europe/Rome:20260107T090000", "DTSTART;TZID=Europe/Rome:20260107T150000", "DTEND;TZID=Europe/Rome:20260107T160000", "SUMMARY:Moved"], ["UID:1", "RECURRENCE-ID;TZID=Europe/Rome:20260108T090000", "DTSTART;TZID=Europe/Rome:20260108T090000", "STATUS:CANCELLED"])
        let e = ICS.upcoming(t, from: at("2026-01-05T00:00:00Z"))
        XCTAssertEqual(e.map(\.title), ["Call, longer name", "Moved", "Call, longer name"]); XCTAssertEqual(e.map(\.start), [at("2026-01-05T08:00:00Z"), at("2026-01-07T14:00:00Z"), at("2026-01-09T08:00:00Z")])
    }
    func testCalendarRules() {
        func starts(_ rule: String, _ start: String, _ from: String, _ days: Int) -> [String] { ICS.upcoming(ics(["UID:1", "DTSTART;TZID=Europe/Rome:" + start, "DURATION:PT1H", "RRULE:" + rule]), from: at(from), days: days).map { ISO8601DateFormatter().string(from: $0.start) } }
        XCTAssertEqual(starts("FREQ=MONTHLY;BYDAY=-1FR", "20250131T100000", "2026-03-01T00:00:00Z", 60), ["2026-03-27T09:00:00Z", "2026-04-24T08:00:00Z"], "local time holds across the clock change")
        XCTAssertEqual(starts("FREQ=MONTHLY", "20260131T100000", "2026-02-01T00:00:00Z", 60), ["2026-03-31T08:00:00Z"], "months without a 31st are skipped")
        XCTAssertEqual(starts("FREQ=WEEKLY;INTERVAL=2;BYDAY=TU,TH;UNTIL=20260120T230000Z", "20260106T100000", "2026-01-01T00:00:00Z", 40), ["2026-01-06T09:00:00Z", "2026-01-08T09:00:00Z", "2026-01-20T09:00:00Z"])
        XCTAssertEqual(starts("FREQ=YEARLY", "20100615T100000", "2026-06-10T00:00:00Z", 14), ["2026-06-15T08:00:00Z"])
        XCTAssertEqual(starts("FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1", "20260130T100000", "2026-02-01T00:00:00Z", 30), ["2026-02-27T09:00:00Z"])
    }
    /// A broken or hostile feed must never take the app down.
    func testCalendarSurvivesNonsense() {
        let big = "9223372036854775807", from = at("2026-01-05T00:00:00Z")
        for rule in ["DAILY", "WEEKLY", "MONTHLY", "YEARLY"].flatMap({ f in ["INTERVAL=\(big)", "INTERVAL=-5", "BYMONTH=\(big),0,99", "BYMONTHDAY=-\(big),\(big)", "BYDAY=\(big)MO,-\(big)TU,XX", "BYDAY=MO;BYSETPOS=\(big),-\(big),0", "COUNT=-1", "UNTIL=99999999T999999Z", "BYMONTH=;BYDAY="].map { "RRULE:FREQ=\(f);\($0)" } }) {
            _ = ICS.upcoming(ics(["UID:1", "DTSTART:20260105T090000Z", rule], ["UID:2", "DTSTART;VALUE=DATE:20260105", rule]), from: from)
        }
        for l in ["RDATE:/,/", "RDATE:", "EXDATE:,", "DURATION:P\(big)\(big)W", "DURATION:" + String(repeating: "9", count: 400) + "P1D", "DTEND:99991231T235959Z", "DTEND:00000000T000000Z", "SUMMARY", ":", ";=:", "DTSTART:99999999"] {
            for start in ["DTSTART:20260105T090000Z", "DTSTART;VALUE=DATE:20260105", "DTSTART:99991231T235959Z", "DTSTART:00010101T000000Z"] { _ = ICS.upcoming(ics(["UID:1", start, l]), from: from) }
        }
        XCTAssertTrue(ICS.upcoming("BEGIN:VEVENT\nEND:VEVENT\nEND:VEVENT\nBEGIN:", from: from).isEmpty)
    }
    /// Many heavy rules in one feed share one limit, and old repeating events do not use it up.
    func testAHostileCalendarCannotKeepTheAppBusy() {
        let heavy = "RRULE:FREQ=YEARLY;BYDAY=" + (1...60).flatMap { n in ["MO", "TU", "WE", "TH", "FR", "SA", "SU"].map { "\(n)\($0)" } }.joined(separator: ",") + ";COUNT=99999999"
        let many = "RRULE:FREQ=DAILY;BYMONTHDAY=31;BYMONTH=2;COUNT=5", from = at("2026-01-05T00:00:00Z")
        for rule in [heavy, many, "RRULE:FREQ=YEARLY;BYDAY=53MO;BYMONTH=2;COUNT=9", "RRULE:FREQ=MONTHLY;BYDAY=" + String(repeating: "9MO,", count: 200)] {
            let t = (["BEGIN:VCALENDAR"] + (0..<3000).flatMap { ["BEGIN:VEVENT", "UID:\($0)", "DTSTART:19000101T090000Z", rule, "END:VEVENT"] }).joined(separator: "\r\n")
            let clock = ContinuousClock(), took = clock.measure { _ = ICS.upcoming(t, from: from) }; XCTAssertLessThan(took, .seconds(20), String(rule.prefix(60)))
        }
        let zones = (["BEGIN:VCALENDAR"] + (0..<30000).flatMap { ["BEGIN:VEVENT", "DTSTART;TZID=No/Where\($0 % 7):20260106T090000", "END:VEVENT"] }).joined(separator: "\n")
        XCTAssertEqual(ICS.upcoming(zones, from: from).count, 40)
    }
    func testManyOldRepeatingEventsAreAllThere() {
        let rules = ["FREQ=DAILY", "FREQ=WEEKLY", "FREQ=MONTHLY;BYMONTHDAY=6", "FREQ=YEARLY;BYMONTH=1;BYMONTHDAY=6", "FREQ=DAILY;INTERVAL=7"]
        let t = (["BEGIN:VCALENDAR"] + (0..<1500).flatMap { ["BEGIN:VEVENT", "UID:\($0)", "SUMMARY:\($0)", "DTSTART:20150106T090000Z", "RRULE:" + rules[$0 % 5], "END:VEVENT"] }).joined(separator: "\r\n")
        XCTAssertEqual(Set(ICS.upcoming(t, from: at("2026-01-06T00:00:00Z"), days: 1, limit: 9999).map(\.title)).count, 1500)
        for (rule, n) in [("FREQ=YEARLY", 3000), ("FREQ=WEEKLY;BYDAY=MO,TU,FR", 3000), ("FREQ=MONTHLY;BYDAY=1TU", 1000), ("FREQ=WEEKLY;COUNT=600", 100), ("FREQ=DAILY;COUNT=4100", 100)] {
            let t = (["BEGIN:VCALENDAR"] + (0..<n).flatMap { ["BEGIN:VEVENT", "SUMMARY:\($0)", "DTSTART;VALUE=DATE:20150106", "RRULE:" + rule, "END:VEVENT"] }).joined(separator: "\r\n")
            XCTAssertEqual(Set(ICS.upcoming(t, from: at("2026-01-06T00:00:00Z"), days: 1, limit: 9999).map(\.title)).count, n, rule)
        }
    }
    private func days(_ rule: String, from: String = "2026-01-01T00:00:00Z", start: String = "20260101T090000Z", _ n: Int = 60) -> [String] { ICS.upcoming(ics(["UID:1", "DTSTART:" + start, "DURATION:PT1H", "RRULE:" + rule]), from: at(from), days: n).map { String(ISO8601DateFormatter().string(from: $0.start).prefix(10)) } }
    func testCalendarRulesWithMonthsAndDays() {
        XCTAssertEqual(days("FREQ=MONTHLY;BYMONTHDAY=1,-1"), ["2026-01-01", "2026-01-31", "2026-02-01", "2026-02-28", "2026-03-01"])
        XCTAssertEqual(days("FREQ=DAILY;BYMONTHDAY=15,-1"), ["2026-01-15", "2026-01-31", "2026-02-15", "2026-02-28"])
        XCTAssertEqual(days("FREQ=DAILY;BYMONTH=2;BYDAY=MO"), ["2026-02-02", "2026-02-09", "2026-02-16", "2026-02-23"])
        XCTAssertEqual(days("FREQ=WEEKLY;BYMONTH=2;BYDAY=SU"), ["2026-02-01", "2026-02-08", "2026-02-15", "2026-02-22"])
        XCTAssertEqual(days("FREQ=MONTHLY;BYMONTH=2,3"), ["2026-02-01", "2026-03-01"])
        XCTAssertEqual(days("FREQ=YEARLY;BYMONTH=11;BYDAY=4TH", 700), ["2026-11-26", "2027-11-25"], "Thanksgiving")
        XCTAssertEqual(days("FREQ=HOURLY"), ["2026-01-01"], "a rule we do not know shows the first date only")
    }
    /// The example from the standard, RFC 5545: the day a week starts on changes the result.
    func testCalendarWeekStart() {
        func week(_ s: String) -> [String] { days("FREQ=WEEKLY;INTERVAL=2;COUNT=4;BYDAY=TU,SU" + s, from: "1997-08-01T00:00:00Z", start: "19970805T090000Z") }
        XCTAssertEqual(week(";WKST=MO"), ["1997-08-05", "1997-08-10", "1997-08-19", "1997-08-24"]); XCTAssertEqual(week(";WKST=SU"), ["1997-08-05", "1997-08-17", "1997-08-19", "1997-08-31"])
        XCTAssertEqual(week(""), week(";WKST=MO")); XCTAssertEqual(week(";WKST=XX"), week(";WKST=MO"))
    }
    func testCalendarTimeZones() {
        func start(_ zone: String) -> Date? { ICS.upcoming(ics(["UID:1", "DTSTART\(zone):20260105T090000", "DURATION:PT1H"]), from: at("2026-01-04T00:00:00Z")).first?.start }
        let rome = at("2026-01-05T08:00:00Z"), here = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: 9))
        for z in ["Europe/Rome", "W. Europe Standard Time", "/freeassociation.sourceforge.net/Europe/Rome"] { XCTAssertEqual(start(";TZID=" + z), rome, z) }
        for z in ["", ";TZID=Nowhere", ";TZID=/"] { XCTAssertEqual(start(z), here, "local time: " + z) }
    }
    func testAllDay() {
        let today = Calendar.current.startOfDay(for: at("2026-01-05T12:00:00Z")), c = Calendar.current.dateComponents([.year, .month, .day], from: today), k = String(format: "%04d%02d%02d", c.year!, c.month!, c.day!)
        let e = ICS.upcoming(ics(["UID:1", "DTSTART;VALUE=DATE:" + k, "SUMMARY:Holiday"]), from: today.addingTimeInterval(3600 * 15)); XCTAssertEqual(e.count, 1); XCTAssertTrue(e[0].allDay); XCTAssertEqual(e[0].start, today)
    }
}

// MARK: Supabase, against a stand-in server

final class Vault: SecretStore, @unchecked Sendable { var value: String?; var token: String? { value.flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8))["token"] } }; func read() -> String? { value }; func save(_ v: String) { value = v }; func clear() { value = nil } }
final class FakeServer: URLProtocol {
    static let lock = NSLock(); static var live = "A1", refreshes = 0, offline = false, seen: [URLRequest] = []
    /// Answers for a path that replace the usual one. `silent` paths never answer.
    static var instead: [String: (code: Int, body: [String: Any])] = [:], silent: Set<String> = [], plain = false
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        Self.lock.lock(); defer { Self.lock.unlock() }; Self.seen.append(request)
        if Self.offline { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        let u = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!, q = Dictionary((u.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { a, _ in a }
        var body = Data(); if let s = request.httpBodyStream { s.open(); var b = [UInt8](repeating: 0, count: 4096); while case let n = s.read(&b, maxLength: 4096), n > 0 { body.append(b, count: n) } }
        let j = (try? JSONDecoder().decode([String: String].self, from: body)) ?? [:]
        func send(_ code: Int, _ o: [String: Any] = [:], _ h: [String: String] = [:]) {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: h)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: o)); client?.urlProtocolDidFinishLoading(self)
        }
        if Self.silent.contains(u.path) { return }
        if Self.plain { client?.urlProtocol(self, didReceive: URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 0, textEncodingName: nil), cacheStoragePolicy: .notAllowed); client?.urlProtocolDidFinishLoading(self); return }
        if let a = Self.instead[u.path] { return send(a.code, a.body) }
        func session() { send(200, ["access_token": Self.live, "refresh_token": "R\(Self.refreshes + 1)", "expires_in": 3600]) }
        guard request.value(forHTTPHeaderField: "apikey") == "pub" else { return send(401, ["message": "Invalid API key"]) }
        if u.path == "/auth/v1/token" {
            if q["grant_type"] == "password" { return j["password"] == "right" ? session() : send(400, ["error_code": "invalid_credentials"]) }
            guard j["refresh_token"] == "R\(Self.refreshes + 1)" else { return send(400, ["msg": "bad refresh"]) }
            Self.refreshes += 1; Self.live = "A\(Self.refreshes + 1)"; return session()
        }
        if u.path == "/auth/v1/logout" { return send(204) }
        guard request.value(forHTTPHeaderField: "Authorization") == "Bearer " + Self.live else { return send(401) }
        if u.path.hasSuffix("/nope") { return send(404) }
        send(200, [:], ["Content-Range": "0-9/" + (u.path.hasSuffix("/leads") ? (q["outcome"] == "is.null" ? "1118" : "1395") : "7")])
    }
}
final class SupabaseTests: XCTestCase {
    var dir: URL!, vault: Vault!
    override func setUp() { FakeServer.live = "A1"; FakeServer.refreshes = 0; FakeServer.offline = false; FakeServer.seen = []; FakeServer.instead = [:]; FakeServer.silent = []; FakeServer.plain = false; dir = FileManager.default.temporaryDirectory.appendingPathComponent("s-" + UUID().uuidString); vault = Vault() }
    func client() -> SupabaseClient { let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [FakeServer.self]; return SupabaseClient(folder: dir, secrets: vault, session: URLSession(configuration: c)) }
    func signedIn() async throws -> SupabaseClient { let s = client(); _ = try await s.signIn(url: "https://x.test/rest/v1", key: "pub", email: "o@x.it", password: "right"); return s }

    func testAddress() { XCTAssertThrowsError(try SupabaseClient.origin("http://evil.example")); XCTAssertThrowsError(try SupabaseClient.origin("hello")); XCTAssertEqual(try SupabaseClient.origin(" https://abc.supabase.co/rest/v1"), "https://abc.supabase.co") }
    func testSignInAndCount() async throws {
        let s = client()
        do { _ = try await s.signIn(url: "https://x.test", key: "pub", email: "o@x.it", password: "wrong"); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "Wrong email or password") }
        var on = await s.status().signedIn; XCTAssertFalse(on)
        on = try await signedIn().status().signedIn; XCTAssertTrue(on)
        let c = await (try signedIn()).counts([.init(table: "leads"), .init(table: "leads", filters: [.init(column: "outcome", test: "is.null")]), .init(table: "phone-lead"), .init(table: "nope"), .init(table: "bad name")])
        XCTAssertEqual(c, [Count(n: 1395), Count(n: 1118), Count(n: 7), Count(error: "No table called nope"), Count(error: "That table name does not look right")])
        let head = FakeServer.seen.last { $0.httpMethod == "HEAD" }; XCTAssertEqual(head?.value(forHTTPHeaderField: "Prefer"), "count=exact")
        XCTAssertFalse(try String(contentsOf: dir.appendingPathComponent("supabase.json"), encoding: .utf8).contains("right")); XCTAssertEqual(vault.token, "R1")
    }
    func testRestartRefreshesOnceAndSavesTheNewToken() async throws {
        _ = try await signedIn(); let s = client(); let c = await s.counts((0..<8).map { .init(table: "t\($0)") })
        XCTAssertTrue(c.allSatisfy { $0.n == 7 }); XCTAssertEqual(FakeServer.refreshes, 1); XCTAssertEqual(vault.token, "R2")
    }
    func testExpiredOnServerRetriesOnce() async throws {
        let s = try await signedIn(); FakeServer.live = "REVOKED"; let c = await s.counts((0..<5).map { .init(table: "t\($0)") })
        XCTAssertTrue(c.allSatisfy { $0.n == 7 }, "\(c)"); XCTAssertEqual(FakeServer.refreshes, 1)
    }
    func testOfflineKeepsTheSessionAndABadTokenEndsIt() async throws {
        _ = try await signedIn(); FakeServer.offline = true; let s = client(); var c = await s.counts([.init(table: "a")]); XCTAssertEqual(c, [Count(error: "No connection")]); XCTAssertEqual(vault.token, "R1")
        FakeServer.offline = false; FakeServer.refreshes = 5; c = await s.counts([.init(table: "a")]); XCTAssertEqual(c[0].error, "Signed out. Sign in again in Settings"); XCTAssertNil(vault.value)
    }
    /// The address sits in a plain file. Whoever changes it must not be sent the token.
    func testTheTokenOnlyGoesToItsOwnAddress() async throws {
        _ = try await signedIn(); let file = dir.appendingPathComponent("supabase.json"), good = try String(contentsOf: file, encoding: .utf8), before = FakeServer.seen.count
        for evil in ["evil.test", "x.test.evil.test", "x.test@evil.test"] {
            try good.replacingOccurrences(of: "x.test", with: evil).write(to: file, atomically: true, encoding: .utf8)
            let s = client(), st = await s.status(); XCTAssertFalse(st.signedIn, evil); let c = await s.counts([.init(table: "a")]); XCTAssertEqual(c, [Count(error: "Sign in to Supabase in Settings")])
        }
        XCTAssertEqual(FakeServer.seen.count, before, "nothing was sent"); try good.write(to: file, atomically: true, encoding: .utf8)
        let s = client(), st = await s.status(); XCTAssertTrue(st.signedIn, "the right address still works")
    }
    /// Up to 2.2.2 the token was kept without its address, so nobody can tell where it belongs.
    func testATokenWithoutAnAddressIsNotUsed() async throws {
        _ = try await signedIn(); vault.value = "R1"; let before = FakeServer.seen.count, s = client(), st = await s.status(); XCTAssertFalse(st.signedIn); XCTAssertEqual(st.email, "o@x.it", "the form is still filled in")
        _ = await s.counts([.init(table: "a")]); XCTAssertEqual(FakeServer.seen.count, before); let again = try await signedIn().status(); XCTAssertTrue(again.signedIn)
    }
    func testBeforeSigningIn() async throws { let s = client(), st = await s.status(); XCTAssertEqual(st, .init()); let c = await s.counts([.init(table: "a")]); XCTAssertEqual(c, [Count(error: "Sign in to Supabase in Settings")]); XCTAssertEqual(try SupabaseClient.origin("https://x.test:8443/a"), "https://x.test:8443") }
    func testSignInSaysWhatIsWrong() async throws {
        for (body, want) in [(["msg": "Locked"], "Locked"), (["error_description": "Too old"], "Too old"), (["message": "No such key"], "No such key"), ([:], "Supabase answered 500")] {
            FakeServer.instead["/auth/v1/token"] = (500, body); do { _ = try await signedIn(); XCTFail(want) } catch { XCTAssertEqual(Problem.say(error), want) }
        }
        FakeServer.instead = [:]; FakeServer.plain = true; do { _ = try await signedIn(); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "Supabase answered 0", "an answer that is not a web answer") }
        XCTAssertNil(vault.value)
    }
    func testASessionWithoutAnEndLastsAnHour() async throws {
        FakeServer.instead["/auth/v1/token"] = (200, ["access_token": "A1", "refresh_token": "R1"]); let s = try await signedIn(), c = await s.counts([.init(table: "a")]); XCTAssertEqual(c[0].n, 7); XCTAssertEqual(FakeServer.refreshes, 0)
    }
    func testAServerProblemKeepsTheSession() async throws {
        _ = try await signedIn(); FakeServer.instead["/auth/v1/token"] = (503, [:]); let c = await client().counts([.init(table: "a")])
        XCTAssertEqual(c, [Count(error: "Supabase answered 503")]); XCTAssertEqual(vault.token, "R1", "only a refused token signs out")
    }
    func testCountsSayWhatIsWrong() async throws {
        let s = try await signedIn(); for (t, code) in [("bad", 400), ("shut", 403), ("down", 500), ("odd", 200)] { FakeServer.instead["/rest/v1/" + t] = (code, [:]) }
        let c = await s.counts(["bad", "shut", "down", "odd"].map { .init(table: $0) } + [.init(table: "a", filters: [.init(column: "a b", test: "eq.1")])])
        XCTAssertEqual(c.map(\.error), ["Check the column names for bad", "No access to shut", "Supabase answered 500", "Supabase did not return a count", "Check the column names for a"])
        FakeServer.plain = true; let p = await s.counts([.init(table: "plain")]); XCTAssertEqual(p[0].error, "Supabase answered 0")
    }
    func testLeavingStopsTheQuestions() async throws {
        let s = try await signedIn(); FakeServer.silent = ["/rest/v1/a", "/rest/v1/b"]; let began = Date.now // these never answer, so only the cancelling can end them
        let c = await Task { withUnsafeCurrentTask { $0?.cancel() }; return await s.counts([.init(table: "a"), .init(table: "b")]) }.value
        XCTAssertEqual(c.map(\.n), [nil, nil]); XCTAssertLessThan(Date.now.timeIntervalSince(began), 10)
    }
    func testSignOut() async throws { let s = try await signedIn(); let st = await s.signOut(); XCTAssertFalse(st.signedIn); XCTAssertNil(vault.value) }
}

// MARK: Private widgets

final class PrivateWidgetTests: XCTestCase {
    static func code(_ json: String) -> String { PrivateWidget.prefix + (try! (Data(json.utf8) as NSData).compressed(using: .zlib) as Data).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    static let shop = #"{"type":"shop","name":"Shop","groups":[{"title":"Orders","rows":[{"label":"Open","table":"orders","filters":[["status","eq.open"]]},{"label":"This week","table":"orders","filters":[["created_at","gte.{midnight-7d}"],["created_at","lte.{now+24h}"]]}]}],"headlines":[{"key":"open","label":"Open","row":0,"caption":"orders open","alertRow":1,"alertCaption":"new"}]}"#
    func testCode() throws {
        let line = Self.code(Self.shop), w = try PrivateWidget.read("  " + line.prefix(20) + "\n" + line.dropFirst(20) + " "); XCTAssertEqual(w.name, "Shop"); XCTAssertEqual(w.rows.count, 2)
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Rome")!
        let q = w.queries(ISO8601DateFormatter().date(from: "2026-01-10T12:00:00Z")!, calendar: c)
        XCTAssertEqual(q[0], CountQuery(table: "orders", filters: [.init(column: "status", test: "eq.open")]))
        XCTAssertEqual(q[1].filters.map(\.test), ["gte.2026-01-02T23:00:00.000Z", "lte.2026-01-11T12:00:00.000Z"])
    }
    func testARowWithoutFilters() throws {
        let w = try PrivateWidget.read(Self.code(#"{"type":"shop","name":"Shop","groups":[{"title":"Orders","rows":[{"label":"All","table":"orders"}]}],"headlines":[{"key":"all","label":"All","row":0,"caption":"orders"}]}"#))
        XCTAssertEqual(w.queries(), [CountQuery(table: "orders")]); XCTAssertNil(w.headlines[0].alertRow)
        let now = ISO8601DateFormatter().date(from: "2026-01-10T12:00:00Z")!; XCTAssertEqual(PrivateWidget.fill("gte.{now}", now), "gte.2026-01-10T12:00:00.000Z"); XCTAssertEqual(PrivateWidget.fill("eq.{later}", now), "eq.{later}")
    }
    func testBadCodes() {
        for bad in ["", "hello", "mensola1.", "mensola1.!!!!", "mensola1.AAAA", Self.code("{}"), Self.code(Self.shop.replacingOccurrences(of: #""row":0"#, with: #""row":9"#)), Self.code(Self.shop.replacingOccurrences(of: #""alertRow":1"#, with: #""alertRow":-1"#)),
                    Self.code(Self.shop.replacingOccurrences(of: #""type":"shop""#, with: #""type":"../x""#)), Self.code(Self.shop.replacingOccurrences(of: #"["status","eq.open"]"#, with: #"["status"]"#)), Self.code(Self.shop.replacingOccurrences(of: #""name":"Shop""#, with: #""name":"Shop","tone":99"#)),
                    Self.code(String(repeating: " ", count: 2_000_000) + Self.shop)] {
            XCTAssertThrowsError(try PrivateWidget.read(bad), String(bad.prefix(60)))
        }
    }
}

// MARK: GitHub, against a stand-in server

final class FakeGitHub: URLProtocol {
    static let lock = NSLock(); static var seen: [URLRequest] = [], good = "ghp_" + String(repeating: "a", count: 30), notifications = 200, partial = false
    static var instead: [String: (code: Int, body: Any)] = [:], plain = false
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        Self.lock.lock(); defer { Self.lock.unlock() }; Self.seen.append(request)
        func send(_ code: Int, _ o: Any = [String: Any]()) {
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: o)); client?.urlProtocolDidFinishLoading(self)
        }
        let auth = request.value(forHTTPHeaderField: "Authorization"), ok = auth == "Bearer " + Self.good, path = request.url!.path
        if auth != nil && !ok { return send(401) }
        func pr(_ n: Int, _ state: Any) -> [String: Any] { ["title": "PR \(n)", "url": "https://github.com/o/r/pull/\(n)", "number": n, "isDraft": false, "repository": ["nameWithOwner": "o/r"], "commits": ["nodes": [["commit": ["statusCheckRollup": state]]]]] }
        func repo(_ name: String) -> [String: Any] { ["full_name": name, "stargazers_count": 5, "forks_count": 1, "open_issues_count": 2, "pushed_at": "2026-01-01T00:00:00Z", "html_url": "https://github.com/" + name] }
        if Self.plain { client?.urlProtocol(self, didReceive: URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 0, textEncodingName: nil), cacheStoragePolicy: .notAllowed); client?.urlProtocolDidFinishLoading(self); return }
        if let a = Self.instead[path] { return send(a.code, a.body) }
        switch path {
        case "/user": ok ? send(200, ["login": "octo"]) : send(401)
        case "/graphql":
            guard ok else { return send(401) }
            var data: [String: Any] = ["review": ["issueCount": 2, "nodes": [pr(1, ["state": "SUCCESS"]), NSNull()]], "mine": ["issueCount": 30, "nodes": [pr(2, ["state": "FAILURE"]), pr(3, NSNull())]], "assigned": ["issueCount": 0, "nodes": []]]
            if Self.partial { data["review"] = NSNull() }
            send(200, ["data": data, "errors": Self.partial ? [["message": "Resource not accessible"]] : []])
        case "/notifications": send(Self.notifications, [["id": "1"], ["id": "2"]])
        case "/repos/o/private": ok ? send(200, repo("o/private")) : send(404)
        case "/repos/org/public": auth == nil ? send(200, repo("org/public")) : send(403)
        default: send(404)
        }
    }
}
final class GitHubTests: XCTestCase {
    var dir: URL!, vault: Vault!
    override func setUp() { FakeGitHub.seen = []; FakeGitHub.good = "ghp_" + String(repeating: "a", count: 30); FakeGitHub.notifications = 200; FakeGitHub.partial = false; FakeGitHub.instead = [:]; FakeGitHub.plain = false; dir = FileManager.default.temporaryDirectory.appendingPathComponent("g-" + UUID().uuidString); vault = Vault() }
    func client() -> GitHubClient { let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [FakeGitHub.self]; return GitHubClient(folder: dir, secrets: vault, session: URLSession(configuration: c)) }

    func testConnectAndInbox() async throws {
        let c = client()
        for bad in ["", "short", "has space in the middle of it", "ghp_" + String(repeating: "b", count: 30)] { do { _ = try await c.signIn(bad); XCTFail(bad) } catch {} }
        XCTAssertNil(vault.value)
        let s = try await c.signIn(" " + FakeGitHub.good + "\n"); XCTAssertEqual(s, .init(login: "octo", signedIn: true)); XCTAssertEqual(vault.value, FakeGitHub.good)
        XCTAssertFalse(try String(contentsOf: dir.appendingPathComponent("github.json"), encoding: .utf8).contains("ghp_"), "the token is only in the keychain")
        let again = client(), box = try await again.inbox()
        XCTAssertEqual(box.review.count, 2); XCTAssertEqual(box.review.items.map(\.number), [1]); XCTAssertEqual(box.mine.count, 30); XCTAssertEqual(box.failing, 1); XCTAssertNil(box.mine.items[1].checks); XCTAssertEqual(box.unread, 2)
        XCTAssertTrue(FakeGitHub.seen.allSatisfy { $0.url?.host == "api.github.com" && $0.url?.scheme == "https" })
    }
    func testLimitedToken() async throws {
        let c = client(); _ = try await c.signIn(FakeGitHub.good); FakeGitHub.notifications = 403; FakeGitHub.partial = true
        let box = try await c.inbox(); XCTAssertNil(box.unread); XCTAssertEqual(box.review.count, 0); XCTAssertEqual(box.mine.count, 30)
    }
    func testExpiredTokenIsForgotten() async throws {
        let c = client(); _ = try await c.signIn(FakeGitHub.good); FakeGitHub.good = "other"
        do { _ = try await c.inbox(); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "The GitHub token has expired. Add a new one in Settings") }
        let on = await c.status().signedIn; XCTAssertFalse(on); XCTAssertNil(vault.value)
    }
    func testRepos() async throws {
        let c = client(); var r = try await c.repo("org/public"); XCTAssertEqual(r.stargazers_count, 5)
        do { _ = try await c.repo("o/private"); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "Not found") }
        do { _ = try await c.repo("../user"); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "Write it as owner/repository") }
        _ = try await c.signIn(FakeGitHub.good); r = try await c.repo("o/private"); XCTAssertEqual(r.full_name, "o/private")
        r = try await c.repo("org/public"); XCTAssertEqual(r.full_name, "org/public", "falls back to no token")
    }
    func testBeforeConnecting() async { let c = client(), s = await c.status(); XCTAssertEqual(s, .init()); do { _ = try await c.inbox(); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "Connect GitHub in Settings") } }
    func testAnInboxWithGaps() async throws {
        let c = client(); _ = try await c.signIn(FakeGitHub.good); FakeGitHub.notifications = 403
        FakeGitHub.instead["/graphql"] = (200, ["data": ["mine": ["issueCount": 1, "nodes": [["title": "T", "url": "u", "number": 4], ["title": "no number"]]]]]); var box = try await c.inbox()
        XCTAssertEqual(box, .init(mine: .init(count: 1, items: [.init(title: "T", repo: "", number: 4, url: "u")]))); XCTAssertEqual(box.failing, 0)
        FakeGitHub.instead["/graphql"] = (200, ["data": ["mine": [String: Any]()]]); box = try await c.inbox(); XCTAssertEqual(box, .init())
    }
    func testGitHubSaysWhatIsWrong() async throws {
        let c = client(); _ = try await c.signIn(FakeGitHub.good)
        for (code, body, want) in [(200, ["errors": [["message": "Try again"]]], "Try again"), (200, [:], "GitHub did not answer the question"), (429, [:], "Limit reached, try later"), (502, [:], "GitHub answered 502")] as [(Int, [String: Any], String)] {
            FakeGitHub.instead["/graphql"] = (code, body); do { _ = try await c.inbox(); XCTFail(want) } catch { XCTAssertEqual(Problem.say(error), want) }
        }
        FakeGitHub.plain = true; do { _ = try await c.inbox(); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "GitHub answered 0") }
        let on = await c.status().signedIn; XCTAssertTrue(on, "none of these signs out")
    }
    func testSignOut() async throws { let c = client(); _ = try await c.signIn(FakeGitHub.good); let s = await c.signOut(); XCTAssertFalse(s.signedIn); XCTAssertNil(vault.value) }
    func testFailingChecks() async throws {
        let c = client(); do { _ = try await c.failing(); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "Connect GitHub in Settings") }
        _ = try await c.signIn(FakeGitHub.good)
        func node(_ name: String, _ state: Any, url: String? = nil) -> [String: Any] { ["nameWithOwner": name, "url": url ?? "https://github.com/" + name, "defaultBranchRef": state is NSNull ? state : ["target": ["statusCheckRollup": ["state": state]]]] }
        let nodes = [node("a/ok", "SUCCESS"), node("a/red", "FAILURE"), node("a/none", NSNull()), node("a/error", "ERROR"), node("a/running", "PENDING"), node("a/elsewhere", "FAILURE", url: "file:///etc")]
        FakeGitHub.instead["/graphql"] = (200, ["data": ["viewer": ["repositories": ["nodes": nodes]]]])
        let f = try await c.failing(); XCTAssertEqual(f, [.init(name: "a/red", url: "https://github.com/a/red"), .init(name: "a/error", url: "https://github.com/a/error")])
        for (code, body, want) in [(200, ["errors": [["message": "Try again"]]], "Try again"), (200, [:], "GitHub did not answer the question"), (502, [:], "GitHub answered 502")] as [(Int, [String: Any], String)] {
            FakeGitHub.instead["/graphql"] = (code, body); do { _ = try await c.failing(); XCTFail(want) } catch { XCTAssertEqual(Problem.say(error), want) }
        }
        FakeGitHub.instead = [:]; FakeGitHub.good = "other"; do { _ = try await c.failing(); XCTFail() } catch { XCTAssertEqual(Problem.say(error), "The GitHub token has expired. Add a new one in Settings") }
    }
}

final class ClaudeTests: XCTestCase {
    func testClaudeSessions() throws {
        func file(_ id: String, _ state: String, pid: Any = 500, turn: String? = nil, event: String? = "2026-01-05T10:00:00.000Z", folder: String = "/work/shop", first: String = "") -> Data {
            var o: [String: Any] = ["id": id, "stato": state, "pid": pid, "cartella": folder, "primaIstruzione": first, "app": "com.example.term"]
            o["inizioTurno"] = turn; o["ultimoEvento"] = event; return try! JSONSerialization.data(withJSONObject: o)
        }
        let at = { (s: String) in ISO8601DateFormatter().date(from: s)! }
        let ask = try XCTUnwrap(ClaudeSession.parse(file("a", "permesso", first: "fix the cart")))
        XCTAssertEqual(ask, ClaudeSession(id: "a", state: .asking, folder: "/work/shop", app: "com.example.term", pid: 500, first: "fix the cart", since: at("2026-01-05T10:00:00Z")))
        XCTAssertEqual(ask.name, "shop"); XCTAssertEqual(ClaudeSession.parse(file("q", "domanda"))?.state, .asking); XCTAssertEqual(ClaudeSession.parse(file("r", "pronta"))?.state, .idle)
        let work = try XCTUnwrap(ClaudeSession.parse(file("w", "lavora", turn: "2026-01-05T09:30:00.000Z"))), done = try XCTUnwrap(ClaudeSession.parse(file("d", "aspetta", event: "2026-01-05T09:00:00.000Z", folder: "/")))
        XCTAssertEqual(work.since, at("2026-01-05T09:30:00Z"), "a working session counts from the start of its turn"); XCTAssertNil(work.first); XCTAssertEqual(done.name, "Session")
        let late = try XCTUnwrap(ClaudeSession.parse(file("l", "aspetta", event: nil, folder: ""))); XCTAssertNil(late.since); XCTAssertEqual(late.name, "Session")
        for bad in [Data("oops".utf8), Data("[]".utf8), file("", "lavora"), file("x", "nuovo"), file("x", "lavora", pid: 1), file("x", "lavora", pid: "7"), file("x", "lavora", pid: 99_999_999_999)] { XCTAssertNil(ClaudeSession.parse(bad)) }
        XCTAssertEqual(ClaudeSession.parse(Data(#"{"id":"n","stato":"pronta","pid":9}"#.utf8)), ClaudeSession(id: "n", state: .idle, folder: "", app: nil, pid: 9, first: nil, since: nil))
        var later = late; later.id = "m"
        let all = [late, done, work, ask]
        XCTAssertEqual(Claude.sorted(all).map(\.id), ["a", "w", "d", "l"], "who asks first, and the one without a time last in its group")
        XCTAssertEqual(Claude.sorted([later, late, done]).map(\.id), ["d", "l", "m"])
        XCTAssertEqual(ClaudeSession.State.allCases.map { Claude.count(all, $0) }, [1, 1, 2])
        XCTAssertEqual(Claude.summary(all), "Claude Code: 1 asks you, 1 working, 2 waiting for you"); XCTAssertEqual(Claude.summary([work]), "Claude Code: 1 working")
        let now = at("2026-01-05T10:00:30Z")
        XCTAssertEqual([ask.since, work.since, done.since, at("2026-01-02T09:00:00Z"), at("2026-01-06T00:00:00Z"), nil].map { Claude.ago($0, now: now) }, ["now", "30 min", "1 h", "3 d", "now", ""])
    }
}

// MARK: The public widgets, against a stand-in web

final class FakeWeb: URLProtocol {
    static let lock = NSLock(); static var answers: [String: (code: Int, text: String)] = [:], seen: [URL] = [], plain = false
    override class func canInit(with r: URLRequest) -> Bool { true }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        Self.lock.lock(); defer { Self.lock.unlock() }; let u = request.url!, a = Self.answers[u.host! + u.path] ?? (404, ""); Self.seen.append(u)
        client?.urlProtocol(self, didReceive: Self.plain ? URLResponse(url: u, mimeType: nil, expectedContentLength: 0, textEncodingName: nil) : HTTPURLResponse(url: u, statusCode: a.code, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(a.text.utf8)); client?.urlProtocolDidFinishLoading(self)
    }
}
final class NetTests: XCTestCase {
    private var real: URLSession!
    override func setUp() { real = Net.session; let c = URLSessionConfiguration.ephemeral; c.protocolClasses = [FakeWeb.self]; Net.session = URLSession(configuration: c); FakeWeb.answers = [:]; FakeWeb.seen = []; FakeWeb.plain = false }
    override func tearDown() { Net.session = real }
    private func says(_ want: String, _ work: () async throws -> Void) async { do { try await work(); XCTFail(want) } catch { XCTAssertEqual(Problem.say(error), want) } }
    private func query(_ u: URL?) -> [String: String] { Dictionary(uniqueKeysWithValues: (u.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []).map { ($0.name, $0.value ?? "") }) }

    func testTheRealSessionGivesUpAndKeepsNothing() { let c = real.configuration; XCTAssertEqual(c.timeoutIntervalForRequest, 12); XCTAssertEqual(c.httpAdditionalHeaders?["User-Agent"] as? String, "Mensola"); XCTAssertEqual(c.urlCache?.diskCapacity ?? 0, 0, "nothing on the disk") }
    func testOnlyWebAddresses() async { for bad in ["", "hello", "file:///etc/hosts", "https://", "ftp://x.test/a"] { await says("Only web addresses work here") { _ = try await Net.data(bad) } }; XCTAssertTrue(FakeWeb.seen.isEmpty) }
    func testProblems() async {
        for (code, want) in [(404, "Not found"), (403, "Limit reached, try later"), (429, "Limit reached, try later"), (500, "The site answered 500")] { FakeWeb.answers["x.test/a"] = (code, ""); await says(want) { _ = try await Net.data("https://x.test/a") } }
        FakeWeb.answers["api.frankfurter.dev/v1/latest"] = (200, "<html>"); await says("The answer was not in the expected form") { _ = try await Net.rates() }
        FakeWeb.plain = true; await says("The site answered 0") { _ = try await Net.data("https://x.test/a") }
    }
    func testCities() async throws {
        let at = "geocoding-api.open-meteo.com/v1/search"; FakeWeb.answers[at] = (200, #"{"results":[{"name":"Rome","admin1":"Lazio","country":"Italy","latitude":41.9,"longitude":12.5},{"name":"Rome","country":"United States","latitude":34.3,"longitude":-85.2}]}"#)
        var c = try await Net.cities("São & Co=1"); XCTAssertEqual(c, [.init(name: "Rome", area: "Lazio, Italy", lat: 41.9, lon: 12.5), .init(name: "Rome", area: "United States", lat: 34.3, lon: -85.2)])
        XCTAssertEqual(query(FakeWeb.seen.last), ["count": "5", "name": "São & Co=1"], "what is typed stays one value")
        FakeWeb.answers[at] = (200, "{}"); c = try await Net.cities("zzz"); XCTAssertEqual(c, [])
    }
    func testWeather() async throws {
        FakeWeb.answers["api.open-meteo.com/v1/forecast"] = (200, #"{"current":{"temperature_2m":7.5,"weather_code":80,"wind_speed_10m":12,"is_day":0},"daily":{"time":["2026-01-05","2026-01-06","2026-01-07"],"weather_code":[1,2,3],"temperature_2m_max":[9,10],"temperature_2m_min":[1,2,3],"precipitation_probability_max":[40,null,5]}}"#)
        let w = try await Net.weather(lat: 41.9, lon: 12.5); XCTAssertEqual(w.temp, 7.5); XCTAssertEqual(w.code, 80); XCTAssertEqual(w.wind, 12); XCTAssertFalse(w.isDay)
        XCTAssertEqual(w.days, [.init(date: "2026-01-05", code: 1, hi: 9, lo: 1, rain: 40), .init(date: "2026-01-06", code: 2, hi: 10, lo: 2, rain: 0)], "a day with a missing value is left out")
        let q = query(FakeWeb.seen.last); XCTAssertEqual(q["latitude"], "41.9"); XCTAssertEqual(q["longitude"], "12.5")
    }
    func testRatesAndNumbers() async throws {
        FakeWeb.answers["api.frankfurter.dev/v1/latest"] = (200, #"{"base":"EUR","rates":{"USD":1.1}}"#); let r = try await Net.rates(); XCTAssertEqual(r, ["USD": 1.1, "EUR": 1])
        FakeWeb.answers["api.frankfurter.dev/v1/latest"]?.text = #"{"rates":{"EUR":0.9}}"#; let e = try await Net.rates(); XCTAssertEqual(e, ["EUR": 1], "a euro is always a euro")
        FakeWeb.answers["x.test/stats"] = (200, #"{"data":[{"visitors":"42"}]}"#); let n = try await Net.number("https://x.test/stats", path: "data[0].visitors"); XCTAssertEqual(n, 42)
        await says("No number found at that path") { _ = try await Net.number("https://x.test/stats", path: "data[1]") }
    }
    func testCalendarAddress() async throws {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        FakeWeb.answers["x.test/me.ics"] = (200, "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nDTSTART:\(f.string(from: .now.addingTimeInterval(86400)))\r\nSUMMARY:Dive\r\nEND:VEVENT\r\nEND:VCALENDAR")
        let e = try await Net.events("webcal://x.test/me.ics"); XCTAssertEqual(e.map(\.title), ["Dive"]); XCTAssertEqual(FakeWeb.seen.last?.scheme, "https")
        FakeWeb.answers["x.test/me.ics"] = (200, "<html>"); await says("That address is not a calendar") { _ = try await Net.events("https://x.test/me.ics") }
    }
}
