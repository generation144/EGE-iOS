import Foundation

enum Subject: String, Codable, CaseIterable, Identifiable {
    case russian, mathematics, computerScience
    var id: String { rawValue }
    var title: String {
        switch self {
        case .russian: "Русский язык"
        case .mathematics: "Профильная математика"
        case .computerScience: "Информатика"
        }
    }
    var icon: String {
        switch self {
        case .russian: "textformat"
        case .mathematics: "function"
        case .computerScience: "terminal"
        }
    }
}

enum AnswerKind: String, Codable, CaseIterable {
    case integer, decimal, digits, text, unordered, integerPair, written
    var title: String {
        switch self {
        case .integer: "Целое число"
        case .decimal: "Десятичное число"
        case .digits: "Последовательность цифр"
        case .text: "Текст"
        case .unordered: "Множество цифр"
        case .integerPair: "Два целых числа через точку с запятой"
        case .written: "Развёрнутый ответ"
        }
    }
}

enum Verdict: String, Codable {
    case correct, incorrect, selfCheck, invalid
}

struct Diagram: Codable, Hashable {
    struct Point: Codable, Hashable {
        var x: Double
        var y: Double
        var label: String
    }

    var points: [Point]
    var closed: Bool = false
    var showsAxes: Bool = false
}

struct Question: Codable, Identifiable, Hashable {
    var id = UUID().uuidString
    var subject: Subject
    var year = 0
    var number: Int
    var topic: String
    var prompt: String
    var kind: AnswerKind
    var answers: [String] = []
    var verified = false
    var caseSensitive = false
    var solution: [String] = []
    var hint = ""
    var choices: [String] = []
    var source = "Авторская тренировка"
    var sourceURL: URL?
    var permission = "Авторский материал приложения"
    var difficulty = 1
    var attachments: [String] = []
    var diagram: Diagram?
    var parameters: [String: Int] = [:]
    var created = Date()
    var updated = Date()

    var canGrade: Bool {
        verified && kind != .written && !answers.isEmpty &&
        answers.allSatisfy { AnswerChecker.normalize($0, kind: kind, caseSensitive: caseSensitive) != nil }
    }

    var fingerprint: String {
        [subject.rawValue, String(year), String(number), prompt]
            .joined(separator: "|").split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }
}

enum AnswerChecker {
    static func check(_ input: String, question: Question) -> Verdict {
        guard let normalized = normalize(input, kind: question.kind, caseSensitive: question.caseSensitive) else {
            return .invalid
        }
        guard question.canGrade else { return .selfCheck }
        return question.answers.contains {
            normalize($0, kind: question.kind, caseSensitive: question.caseSensitive) == normalized
        } ? .correct : .incorrect
    }

    static func pair(_ input: String, allowMissing: Bool = false) -> [String?] {
        let values = input.components(separatedBy: ";")
        guard values.count == 2 else { return [] }
        let parsed = values.map { normalize($0, kind: .integer) }
        let accepted = zip(values, parsed).allSatisfy { $0.1 != nil || allowMissing && $0.0.trimmingCharacters(in: .whitespaces).isEmpty }
        return accepted && parsed.contains(where: { $0 != nil }) ? parsed : []
    }

    static func normalize(_ input: String, kind: AnswerKind, caseSensitive: Bool = false) -> String? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard !value.isEmpty else { return nil }
        switch kind {
        case .integer, .decimal:
            let number = value.replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: ",", with: ".")
            let pattern = kind == .integer ? #"^[+-]?[0-9]+$"# : #"^[+-]?[0-9]+(\.[0-9]+)?$"#
            guard number.range(of: pattern, options: .regularExpression) != nil else { return nil }
            let parts = number.drop(while: { $0 == "-" || $0 == "+" }).split(separator: ".")
            let digits = parts[0].drop(while: { $0 == "0" })
            let fraction = parts.count == 2 ? String(parts[1].reversed().drop(while: { $0 == "0" }).reversed()) : ""
            let sign = number.hasPrefix("-") && (!digits.isEmpty || !fraction.isEmpty) ? "-" : ""
            return sign + (digits.isEmpty ? "0" : String(digits)) + (fraction.isEmpty ? "" : "." + fraction)
        case .digits, .unordered:
            guard value.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            if kind == .digits { return value }
            guard Set(value).count == value.count else { return nil }
            return String(value.sorted())
        case .integerPair:
            let values = pair(value)
            return values.count == 2 ? values.compactMap { $0 }.joined(separator: ";") : nil
        case .text:
            return caseSensitive ? value : value.lowercased()
        case .written:
            return value
        }
    }
}

struct Attempt: Codable, Identifiable, Hashable {
    var id = UUID()
    var question: Question
    var input: String
    var verdict: Verdict
    var date = Date()
    var seconds: Int
}
