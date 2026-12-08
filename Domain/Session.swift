import Foundation
import Observation

enum SessionMode: String, Codable, CaseIterable, Identifiable {
    case direct = "Как на ЕГЭ"
    case choice = "Выбор ответа"
    case trueFalse = "Верно или ошибка"
    case exam = "Вариант"
    var id: String { rawValue }
}

struct ExamRules: Codable, Hashable {
    var year: Int
    var requiredNumbers: [Int]
    var durationMinutes: Int
    var points: [Int: Int]
    var scale: [Int: Int]?
    var source: URL

    func valid(for questions: [Question]) -> Bool {
        let numbers = questions.map(\.number)
        return year > 0 && !questions.isEmpty && durationMinutes > 0 && durationMinutes <= 1440 &&
            Set(numbers).count == numbers.count && numbers.sorted() == requiredNumbers.sorted() &&
            Set(points.keys) == Set(numbers) && points.values.allSatisfy { (1...100).contains($0) } &&
            questions.allSatisfy { $0.year == year && $0.subject == questions.first?.subject }
    }
}

struct QuestionSet: Codable, Identifiable {
    var id = UUID()
    var title: String
    var questions: [Question]
    var rules: ExamRules?
}

struct Session: Codable, Identifiable {
    var id = UUID()
    var title: String
    var mode: SessionMode
    var questions: [Question]
    var rules: ExamRules?
    var index = 0
    var inputs: [String: String] = [:]
    var results: [String: Verdict] = [:]
    var choices: [String: String] = [:]
    var secondsByQuestion: [String: Int]?
    var started = Date()
    var finished: Date?

    var question: Question { questions[index] }
    var attemptDate: Date { finished ?? Date() }
    var elapsed: Int { max(0, Int(attemptDate.timeIntervalSince(started))) }
    var correct: Int { results.values.filter { $0 == .correct }.count }
    var errors: Int { results.values.filter { $0 == .incorrect }.count }
    var deadline: Date? { rules.map { started.addingTimeInterval(Double($0.durationMinutes) * 60) } }
    var primary: Int? {
        guard let rules, rules.valid(for: questions) else { return nil }
        return questions.reduce(0) { total, question in
            if results[question.id] == .correct { return total + rules.points[question.number, default: 0] }
            if rules.year == 2027 && rules.source == Specifications.source {
                return total + Specifications.partialPoints(for: question, input: inputs[question.id, default: ""])
            }
            return total
        }
    }
    var score: Int? {
        guard let primary, questions.allSatisfy(\.canGrade),
              !results.values.contains(.selfCheck)
        else { return nil }
        return rules?.scale?[primary].flatMap { (0...100).contains($0) ? $0 : nil }
    }

    mutating func record(_ input: String, for question: Question, seconds: Int) -> Attempt? {
        guard results[question.id] == nil else { return nil }
        var verdict = AnswerChecker.check(input, question: question)
        if verdict == .invalid && mode == .exam &&
            !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            verdict = question.canGrade ? .incorrect : .selfCheck
        }
        guard verdict != .invalid else { return nil }
        inputs[question.id] = input
        results[question.id] = verdict
        return Attempt(question: question, input: input, verdict: verdict, seconds: seconds)
    }

    mutating func retry() {
        inputs[question.id] = nil
        results[question.id] = nil
    }

    mutating func submit() -> [Attempt] {
        guard finished == nil else { return [] }
        finished = min(Date(), deadline ?? .distantFuture)
        return questions.compactMap { question in
            guard let input = inputs[question.id] else { return nil }
            return record(input, for: question, seconds: secondsByQuestion?[question.id] ?? 0)
        }
    }
}

struct ReviewState: Codable {
    var interval = 0
    var due = Date()
    var mastered = false

    mutating func record(_ verdict: Verdict, date: Date) {
        if verdict == .incorrect {
            interval = 0
            due = date
            mastered = false
        } else if verdict == .correct {
            interval = interval == 0 ? 1 : min(interval * 2, 60)
            due = date.addingTimeInterval(Double(interval) * 86400)
        }
    }
}

struct ProgressBackup: Codable {
    var version = 1
    var attempts: [Attempt]
    var reviews: [String: ReviewState]
    var session: Session?
    var exam: Session?
}

extension Session: Hashable {
    // Synthesized equality includes answers, current index and completion for Observation.
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
