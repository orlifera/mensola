import Foundation

/// Small arithmetic parser: + - * / ^ % ( ) and decimals.
struct Calculator {
    private let s: [Character]; private var i = 0
    static func run(_ text: String) throws -> Double {
        var t = text.filter { !$0.isWhitespace }
        for (a, b) in [("×", "*"), ("x", "*"), ("÷", "/"), ("−", "-"), (",", ".")] { t = t.replacingOccurrences(of: a, with: b) }
        guard !t.isEmpty, t.count <= 500 else { throw bad }
        var c = Calculator(s: Array(t)); let v = try c.sum()
        guard c.i == c.s.count else { throw bad }
        guard v.isFinite else { throw Problem("Not a number") }
        return Double(String(format: "%.12g", v)) ?? v
    }
    private static let bad = Problem("Check the sum")
    private init(s: [Character]) { self.s = s }
    private var at: Character? { i < s.count ? s[i] : nil }
    private mutating func eat(_ c: Character) -> Bool { if at == c { i += 1; return true }; return false }
    private mutating func digits() -> String { var o = ""; while let c = at, ("0"..."9").contains(c) { o.append(c); i += 1 }; return o }
    private mutating func number() throws -> Double {
        var t = digits(); if eat(".") { let f = digits(); guard !(t.isEmpty && f.isEmpty) else { throw Self.bad }; t = (t.isEmpty ? "0" : t) + "." + (f.isEmpty ? "0" : f) }
        guard !t.isEmpty else { throw Self.bad }
        if at == "e" || at == "E" {
            let back = i; i += 1; var sign = ""; if eat("-") { sign = "-" } else { _ = eat("+") }
            let e = digits(); if e.isEmpty { i = back } else { t += "e" + sign + e }
        }
        guard let v = Double(t) else { throw Self.bad }; return v
    }
    private mutating func atom() throws -> Double {
        var v: Double
        if eat("(") { v = try sum(); guard eat(")") else { throw Self.bad } } else { v = try number() }
        while eat("%") { v /= 100 }
        return v
    }
    private mutating func power() throws -> Double { let b = try atom(); return eat("^") ? pow(b, try unary()) : b }
    private mutating func unary() throws -> Double { if eat("-") { return -(try unary()) }; if eat("+") { return try unary() }; return try power() }
    private mutating func product() throws -> Double {
        var v = try unary(), times = eat("*")
        while times || eat("/") { if times { v *= try unary() } else { v /= try unary() }; times = eat("*") }
        return v
    }
    private mutating func sum() throws -> Double {
        var v = try product(), plus = eat("+")
        while plus || eat("-") { if plus { v += try product() } else { v -= try product() }; plus = eat("+") }
        return v
    }
}

enum Units {
    static let groups: [(name: String, units: [(name: String, size: Double)])] = [
        ("Length", [("m", 1), ("km", 1000), ("cm", 0.01), ("mm", 0.001), ("in", 0.0254), ("ft", 0.3048), ("yd", 0.9144), ("mi", 1609.344)]),
        ("Weight", [("kg", 1), ("g", 0.001), ("lb", 0.45359237), ("oz", 0.028349523125), ("t", 1000)]),
        ("Volume", [("l", 1), ("ml", 0.001), ("US gal", 3.785411784), ("US cup", 0.2365882365), ("US fl oz", 0.0295735295625)]),
        ("Data", [("MB", 1), ("KB", 0.001), ("GB", 1000), ("TB", 1e6), ("MiB", 1.048576), ("GiB", 1073.741824)]),
        ("Temperature", [("°C", 1), ("°F", 1), ("K", 1)])]
    static func names(_ group: String) -> [String] { groups.first { $0.name == group }?.units.map(\.name) ?? [] }
    static func convert(_ group: String, _ v: Double, _ a: String, _ b: String) -> Double? {
        if group == "Temperature" {
            let c = a == "°F" ? (v - 32) / 1.8 : a == "K" ? v - 273.15 : v
            return b == "°F" ? c * 1.8 + 32 : b == "K" ? c + 273.15 : c
        }
        let u = groups.first { $0.name == group }?.units
        guard let x = u?.first(where: { $0.name == a }), let y = u?.first(where: { $0.name == b }) else { return nil }
        return v * x.size / y.size
    }
}
