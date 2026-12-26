import Foundation

/// A raw JSON value. Widget settings stay in this form so nothing we do not understand is lost.
enum JSON: Codable, Equatable {
    case null, bool(Bool), number(Double), string(String), array([JSON]), object([String: JSON])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSON].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSON].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
    var string: String? { if case .string(let v) = self { return v }; return nil }
    var number: Double? { if case .number(let v) = self { return v }; return nil }
    var bool: Bool? { if case .bool(let v) = self { return v }; return nil }
    var array: [JSON]? { if case .array(let v) = self { return v }; return nil }
    var object: [String: JSON]? { if case .object(let v) = self { return v }; return nil }
    subscript(key: String) -> JSON {
        get { object?[key] ?? .null }
        set { var o = object ?? [:]; o[key] = newValue; self = .object(o) }
    }

    /// The number at a dotted path such as `data[0].visitors`. Text that looks like a number counts.
    func pick(_ path: String) throws -> Double {
        var v = self
        for k in path.split(whereSeparator: { ".[]".contains($0) }).map(String.init) {
            if case .array(let a) = v { guard let i = Int(k), a.indices.contains(i) else { throw Problem("No number found at that path") }; v = a[i] }
            else { v = v[k] }
        }
        if let n = v.number { return n }
        if let s = v.string?.trimmingCharacters(in: .whitespaces), let n = Double(s), n.isFinite { return n }
        throw Problem("No number found at that path")
    }
}

/// An error whose text is meant for the person using the app.
struct Problem: LocalizedError, Equatable {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
    static func say(_ e: Error) -> String { e is URLError ? "No connection" : e is DecodingError ? "The answer was not in the expected form" : e.localizedDescription }
}
