import SwiftUI

// To-do, Note, Focus timer, Water, Countdown: small things you keep yourself.

@MainActor enum TodoWidget {
    static let info = WidgetInfo(type: "todos", name: "To-do", about: "A short list you can tick off", tone: 3, symbol: "checklist",
        face: { _, _ in let all = store.state.data.todos, open = all.filter { !$0.done }; return AnyView(Group { Big("\(open.count)"); Sub(open.first?.text ?? (all.isEmpty ? "Nothing to do" : "All done")) }) }, card: { _, _ in AnyView(TodoCard()) })
}
private struct TodoCard: View {
    @State private var text = ""; @FocusState private var typing: Bool
    var body: some View {
        let all = store.state.data.todos
        Card {
            TextField("New task", text: $text, prompt: Text("Add a task and press Return")).textFieldStyle(.roundedBorder).focused($typing)
                .onSubmit { let t = text.trimmingCharacters(in: .whitespacesAndNewlines); if !t.isEmpty { store.update { $0.data.todos.append(Todo(t)) }; text = "" }; typing = true }
            ForEach(all.filter { !$0.done } + all.filter(\.done)) { t in
                HStack(alignment: .firstTextBaseline) {
                    Toggle(isOn: Binding(get: { t.done }, set: { v in store.update { s in if let i = s.data.todos.firstIndex(where: { $0.id == t.id }) { s.data.todos[i].done = v } } })) {
                        Text(t.text).strikethrough(t.done).foregroundStyle(t.done ? .secondary : .primary).fixedSize(horizontal: false, vertical: true)
                    }.toggleStyle(.checkbox)
                    Spacer(); IconButton("xmark", "Delete \(t.text)") { store.update { $0.data.todos.removeAll { $0.id == t.id } } }
                }
            }
            if all.contains(where: \.done) { Button("Clear finished") { store.update { $0.data.todos.removeAll(where: \.done) } } }
        }
    }
}

@MainActor enum NoteWidget {
    static let info = WidgetInfo(type: "notes", name: "Note", about: "One page of plain text, always there", tone: 1, symbol: "note.text",
        face: { _, _ in let first = store.state.data.note.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n").first; return AnyView(Group { TileIcon("note.text"); Sub(first.map(String.init) ?? "Empty note") }) }, card: { _, _ in AnyView(NoteCard()) })
}
private struct NoteCard: View {
    @FocusState private var typing: Bool
    var body: some View {
        TextEditor(text: Binding(get: { store.state.data.note }, set: { v in store.update { $0.data.note = v } })).font(.system(size: 13)).scrollContentBackground(.hidden).padding(6).frame(height: 230)
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8)).focused($typing).accessibilityLabel("Note")
            .overlay(alignment: .topLeading) { if store.state.data.note.isEmpty { Text("Write anything. It saves as you type.").foregroundStyle(.primary.opacity(0.75)).padding(.leading, 11).padding(.top, 6).allowsHitTesting(false).accessibilityHidden(true) } }
    }
}

@MainActor enum FocusWidget {
    static let info = WidgetInfo(type: "focus", name: "Focus timer", about: "Timed sessions with a finish alert", tone: 2, symbol: "timer", tick: { _ in store.state.data.focus.running ? 1 : nil },
        fill: { now in let f = store.state.data.focus; return 1 - Double(f.remaining(now)) / Double(f.minutes * 60) },
        face: { _, now in let f = store.state.data.focus; return AnyView(Group { Big(Fmt.clock(f.remaining(now))); Sub(f.running ? "Focusing" : f.done > 0 ? "\(f.done) done today" : "Focus") }) }, card: { _, now in AnyView(FocusCard(now: now)) })
}
private struct FocusCard: View {
    let now: Date
    var body: some View {
        let f = store.state.data.focus
        Card {
            HugeText(Fmt.clock(f.remaining(now))); Hint(f.done == 1 ? "1 session finished today" : "\(f.done) sessions finished today")
            Picker("Minutes", selection: Binding(get: { f.minutes }, set: { m in store.update { $0.data.focus.minutes = m; $0.data.focus.left = m * 60; $0.data.focus.running = false } })) { ForEach([5, 15, 25, 45, 60], id: \.self) { Text("\($0)").accessibilityLabel("\($0) minutes").tag($0) } }.pickerStyle(.segmented)
            HStack {
                Button(f.running ? "Pause" : f.left < f.minutes * 60 ? "Resume" : "Start") {
                    if !f.running { Notify.ask() }
                    store.update { s in let left = s.data.focus.remaining(); if f.running { s.data.focus.running = false; s.data.focus.left = left } else { s.data.focus.running = true; s.data.focus.endsAt = Date.now.ms + Double(left) * 1000 } }
                }.buttonStyle(.borderedProminent)
                Button("Reset") { store.update { $0.data.focus.running = false; $0.data.focus.left = $0.data.focus.minutes * 60 } }
            }
        }
    }
}

@MainActor enum WaterWidget {
    static let info = WidgetInfo(type: "water", name: "Water", about: "Count glasses, with optional reminders", tone: 0, symbol: "drop",
        fill: { _ in let w = store.state.data.water; return Double(w.glasses) / Double(w.goal) }, face: { _, _ in let w = store.state.data.water; return AnyView(Group { Big("\(w.glasses)/\(w.goal)"); Sub("glasses") }) }, card: { _, _ in AnyView(WaterCard()) })
}
private struct WaterCard: View {
    var body: some View {
        let w = store.state.data.water
        Card {
            HugeText("\(w.glasses) of \(w.goal)")
            HStack { Button("Add a glass") { store.update { $0.data.water.glasses += 1; $0.data.water.last = Date.now.ms } }.buttonStyle(.borderedProminent); Button("Undo") { store.update { $0.data.water.glasses -= 1 } }.disabled(w.glasses == 0) }
            Stepper("Daily goal: \(w.goal)", value: Binding(get: { w.goal }, set: { v in store.update { $0.data.water.goal = v } }), in: 1...20)
            Picker("Remind me, 9:00 to 21:00", selection: Binding(get: { w.every }, set: { v in if v > 0 { Notify.ask() }; store.update { $0.data.water.every = v; $0.data.water.last = Date.now.ms } })) {
                Text("Off").tag(0); Text("Every 45 min").tag(45); Text("Every hour").tag(60); Text("Every 90 min").tag(90); Text("Every 2 hours").tag(120)
            }
        }
    }
}

@MainActor enum CountdownWidget {
    static let info = WidgetInfo(type: "countdown", name: "Countdown", about: "Days until a date", tone: 3, symbol: "calendar.badge.clock", tick: { _ in 60 }, face: { w, now in
        guard let d = w.cfg["date"].string.flatMap(Day.date) else { return AnyView(Group { Big("–"); Sub("Pick a date") }) }
        let n = Day.between(now, d), label = w.cfg["label"].string?.nilIfEmpty ?? "the day"
        return AnyView(Group { Big("\(abs(n))"); Sub("\(abs(n) == 1 ? "day" : "days") \(n < 0 ? "since" : "to") \(label)") })
    }, card: { w, _ in AnyView(CountdownCard(item: w)) })
}
private struct CountdownCard: View {
    let item: WidgetItem
    var body: some View {
        Card {
            Text("What is it?"); TextField("What is it?", text: Binding(get: { item.cfg["label"].string ?? "" }, set: { store.set(item.id, ["label": .string($0)]) }), prompt: Text("Launch")).textFieldStyle(.roundedBorder).labelsHidden()
            DatePicker("Date", selection: Binding(get: { item.cfg["date"].string.flatMap(Day.date) ?? .now }, set: { store.set(item.id, ["date": .string(Fmt.date($0, "yyyy-MM-dd"))]) }), displayedComponents: .date).datePickerStyle(.graphical).labelsHidden().frame(maxWidth: .infinity)
        }
    }
}
