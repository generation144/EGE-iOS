import XCTest
#if canImport(SwiftData) && os(iOS)
import SwiftData
#endif
@testable import EGE

final class EGETests: XCTestCase {
    func testExactDecimalNormalization() {
        var question = Seed.generate(.mathematics, 6, 3)
        question.kind = .decimal
        question.answers = ["-0,50", "2,25"]
        XCTAssertEqual(AnswerChecker.check("−00.500", question: question), .correct)
        XCTAssertEqual(AnswerChecker.check("+02,250", question: question), .correct)
        XCTAssertEqual(AnswerChecker.check("2,25000000001", question: question), .incorrect)
        XCTAssertEqual(AnswerChecker.check("2.2,5", question: question), .invalid)
        XCTAssertEqual(AnswerChecker.check("  ", question: question), .invalid)
        XCTAssertEqual(AnswerChecker.check("1e3", question: question), .invalid)
    }

    func testOrderAndCaseArePerQuestion() {
        var question = Seed.bank[0]
        question.kind = .digits
        question.answers = ["012"]
        XCTAssertEqual(AnswerChecker.check("012", question: question), .correct)
        XCTAssertEqual(AnswerChecker.check("210", question: question), .incorrect)
        XCTAssertEqual(AnswerChecker.check("0 12", question: question), .invalid)
        question.kind = .unordered
        XCTAssertEqual(AnswerChecker.check("210", question: question), .correct)
        XCTAssertEqual(AnswerChecker.check("0012", question: question), .invalid)
        question.kind = .text
        question.answers = ["Ёж"]
        question.caseSensitive = true
        XCTAssertEqual(AnswerChecker.check("ёж", question: question), .incorrect)
        question.caseSensitive = false
        XCTAssertEqual(AnswerChecker.check("ёж", question: question), .correct)
        question.verified = false
        XCTAssertEqual(AnswerChecker.check("ёж", question: question), .selfCheck)
    }

    func testGeneratedKeysAgainstIndependentComputations() {
        for n in 1...150 {
            let square = (0..<n).reduce(0) { $0 + 2 * $1 + 1 }
            let expected: [(Subject, Int, Int)] = [
                (.mathematics, 1, Int(sqrt(pow(Double(3*n), 2) + pow(Double(4*n), 2)))),
                (.mathematics, 4, 100 * (3*n) / (10*n)),
                (.mathematics, 6, (5*n+n)/3),
                (.mathematics, 8, (2*n+1)*(2*n+1)+n*(2*n+1)-(2*n)*(2*n)-n*(2*n)-1),
                (.mathematics, 9, n),
                (.mathematics, 15, ((-n)...(4*n)).filter { ($0-n)*($0-3*n) < 0 }.count),
                (.computerScience, 1, ((n+1)...(3*n)).count),
                (.computerScience, 4, 8*n*3/8),
                (.computerScience, 6, square),
                (.computerScience, 8, Int(pow(2.0, Double(n%8+2)))),
                (.computerScience, 9, n*13)
            ]
            for (subject, number, value) in expected {
                let question = Seed.generate(subject, number, n)
                XCTAssertEqual(AnswerChecker.check(String(value), question: question), .correct)
                XCTAssertEqual(AnswerChecker.check(String(value+19), question: question), .incorrect)
                XCTAssertFalse(question.solution.isEmpty)
                XCTAssertEqual(question.parameters, ["n": n])
            }
        }
    }

    func testSessionAndBackup() throws {
        let question = Seed.generate(.mathematics, 6, 1)
        var session = Session(title: question.topic, mode: .direct, questions: [question])
        let first = try XCTUnwrap(session.record("4", for: question, seconds: 5))
        XCTAssertNil(session.record("2", for: question, seconds: 5))
        session.retry()
        XCTAssertNil(session.inputs[question.id])
        let second = try XCTUnwrap(session.record("2", for: question, seconds: 5))
        XCTAssertNotEqual(first.id, second.id)
        let data = try JSONEncoder().encode(ProgressBackup(attempts: [first, second], reviews: [:], session: session))
        let restored = try JSONDecoder().decode(ProgressBackup.self, from: data)
        XCTAssertEqual(restored.attempts.map(\.verdict), [.incorrect, .correct])
        XCTAssertEqual(restored.session?.correct, 1)
    }

    func testFullMathVariantAndScalePolicy() {
        let set = MathVariant.set
        XCTAssertEqual(set.questions.count, 19)
        XCTAssertTrue(set.rules?.valid(for: set.questions) == true)
        XCTAssertEqual(set.rules?.points.values.reduce(0, +), 32)
        var session = Session(title: set.title, mode: .exam, questions: set.questions, rules: set.rules)
        for question in set.questions where question.canGrade { session.inputs[question.id] = question.answers[0] }
        XCTAssertEqual(session.submit().count, 12)
        XCTAssertEqual(session.primary, 12)
        XCTAssertNil(session.score)
        XCTAssertTrue(session.submit().isEmpty)
    }

    func testPartialScoring() {
        var question = Question(subject: .russian, year: 2027, number: 8, topic: "Синтаксис",
                                prompt: "Сопоставление", kind: .digits, answers: ["12345"], verified: true)
        XCTAssertEqual(Specifications.partialPoints(for: question, input: "12354"), 1)
        XCTAssertEqual(Specifications.partialPoints(for: question, input: "12453"), 0)
        XCTAssertEqual(Specifications.partialPoints(for: question, input: "123456"), 0)
        question.subject = .computerScience
        question.number = 26
        question.kind = .integerPair
        question.answers = ["12;34"]
        XCTAssertEqual(Specifications.partialPoints(for: question, input: "34;12"), 1)
        XCTAssertEqual(Specifications.partialPoints(for: question, input: ";34"), 1)
        XCTAssertEqual(Specifications.partialPoints(for: question, input: "1;2"), 0)
    }

    func testImportSupportsQuotesAndMarksKeysUnverified() throws {
        let csv = "number;topic;prompt;kind;answer\n4;Вероятность;\"Пусть \"\"x\"\"; найдите x\";decimal;0,5"
        let question = try XCTUnwrap(ImportParser.parseCSV(csv, subject: .mathematics, year: 2027, label: "Локальный файл").first)
        XCTAssertEqual(question.prompt, "Пусть \"x\"; найдите x")
        XCTAssertEqual(question.answers, ["0,5"])
        XCTAssertFalse(question.canGrade)
        XCTAssertEqual(AnswerChecker.check("0,5", question: question), .selfCheck)
    }

    func testAllPublishedStructuresAndAuthorKeys() {
        let cases: [(QuestionSet, Int, Int, Int)] = [
            (RussianVariant.set, 27, 26, 50),
            (MathVariant.set, 19, 12, 32),
            (ComputingVariant.set, 27, 27, 29)
        ]
        for (set, size, gradeable, maximum) in cases {
            XCTAssertTrue(set.rules?.valid(for: set.questions) == true)
            XCTAssertEqual(set.questions.count, size)
            XCTAssertEqual(set.questions.filter(\.canGrade).count, gradeable)
            XCTAssertEqual(set.rules?.points.values.reduce(0, +), maximum)
            XCTAssertTrue(set.questions.allSatisfy { !$0.solution.isEmpty })
        }
        XCTAssertEqual(AnswerChecker.check("да", question: RussianVariant.questions[0]), .correct)
        let computingSet = ComputingVariant.set
        var computingRules = Specifications.rules(.computerScience)
        computingRules.scale = [29: 100]
        var exam = Session(title: computingSet.title, mode: .exam, questions: computingSet.questions, rules: computingRules)
        for question in exam.questions { exam.inputs[question.id] = question.answers[0] }
        _ = exam.submit()
        XCTAssertEqual(exam.primary, 29)
        XCTAssertEqual(exam.score, 100)

        let computing = ComputingVariant.questions
        let first = (1...30).first {
            let ones = String($0, radix: 2).filter { $0 == "1" }.count
            return $0 * 2 + (ones.isMultiple(of: 2) ? 1 : 0) > 20
        }
        XCTAssertEqual(computing[4].answers.first, first.map(String.init))

        let boxes = [2, 4, 7, 10, 13, 16]
        let best = (1..<(1 << boxes.count)).compactMap { mask -> [Int]? in
            let selected = boxes.indices.filter { (mask & (1 << $0)) != 0 }.map { boxes[$0] }
            return selected.reduce(0, +) <= 30 ? selected : nil
        }.max { ($0.count, $0.max() ?? 0) < ($1.count, $1.max() ?? 0) }
        XCTAssertEqual(computing[25].answers.first, best.map { "\($0.count);\($0.max() ?? 0)" })
    }

    func testTextImportKeepsChoicesAndReadsNumberedKeyAsDraft() {
        let source = "Русский язык\nЗадание 1 Выберите слово.\n1) лес\n2) поле\nЗадание 2 Краткий ответ.\nОтветы\n1 | лес\n2 | 23"
        let questions = ImportParser.parseText(source, subject: .mathematics, year: 2027, label: "Черновик")
        XCTAssertEqual(questions.map(\.number), [1, 2])
        XCTAssertTrue(questions.first?.prompt.contains("2) поле") == true)
        XCTAssertEqual(questions.first?.answers, ["лес"])
        XCTAssertTrue(questions.allSatisfy { !$0.verified && $0.subject == .russian })
    }

    func testSecondRussianVariantCoverageAndKeys() {
        let run = RussianVariantTwo.set
        XCTAssertTrue(run.rules?.valid(for: run.questions) == true)
        XCTAssertEqual(run.questions.map(\.number), Array(1...27))
        let all = RussianVariant.questions + run.questions + Seed.bank.filter { $0.subject == .russian }
        XCTAssertEqual(Set(all.map(\.id)).count, 62)
        XCTAssertEqual(Set(all.map(\.fingerprint)).count, 62)
        XCTAssertEqual(all.filter(\.canGrade).count, 60)

        let keys = ["и", "2", "13", "123", "надеть", "вниз", "семисот", "41326", "134", "12",
                    "134", "13", "124", "13", "13", "1", "12", "12", "1", "13", "13", "51342",
                    "13", "124", "тома", "47"]
        var exam = Session(title: run.title, mode: .exam, questions: run.questions, rules: run.rules)
        for (question, key) in zip(run.questions, keys) {
            XCTAssertTrue(question.solution.count >= 2, "№ \(question.number)")
            XCTAssertEqual(AnswerChecker.check(key, question: question), .correct, "№ \(question.number)")
            exam.inputs[question.id] = key
        }
        let essay = run.questions[26]
        XCTAssertEqual(AnswerChecker.check("Ответ на сочинение", question: essay), .selfCheck)
        exam.inputs[essay.id] = "Ответ на сочинение"
        XCTAssertEqual(exam.submit().count, 27)
        XCTAssertEqual(exam.correct, 26)
        XCTAssertEqual(exam.primary, 28)
        XCTAssertNil(exam.score)
    }

    func testNativeFormulaFormatting() {
        XCTAssertEqual(InlineMath.format(#"\frac{3}{4}+x^2"#), "³⁄₄+x²")
        XCTAssertEqual(InlineMath.format(#"\sqrt{9}+10_2"#), "√(9)+10₂")
    }

    #if canImport(SwiftData) && os(iOS)
    @MainActor
    func testSwiftDataStoresSeparateAttemptsAndRestoreIsIdempotent() throws {
        let schema = Schema(versionedSchema: AppSchema.self)
        let container = try ModelContainer(for: schema, migrationPlan: AppMigrations.self,
                                           configurations: [ModelConfiguration(isStoredInMemoryOnly: true)])
        let store = Repository(context: container.mainContext)
        let question = Seed.bank[0]
        var session = Session(title: question.topic, mode: .direct, questions: [question])
        let first = try XCTUnwrap(session.record("свёкла", for: question, seconds: 2))
        try store.save(session: session, attempts: [first])
        session.retry()
        let second = try XCTUnwrap(session.record("договор", for: question, seconds: 4))
        try store.save(session: session, attempts: [second])
        let backup = try store.backup()
        XCTAssertEqual(backup.attempts.count, 2)
        XCTAssertEqual(backup.reviews[question.id]?.interval, 1)
        try store.restore(backup)
        XCTAssertEqual(try store.backup().attempts.count, 2)
        try store.resetProgress()
        XCTAssertTrue(try store.backup().attempts.isEmpty)
    }
    #endif
}
