import XCTest
@testable import EGE

final class PracticeTests: XCTestCase {
    func testEveryTopicHasFiftyDistinctExercises() throws {
        #if os(iOS)
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Practice", withExtension: "jsonl"))
        #else
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Practice.jsonl")
        #endif
        var ids = Set<String>()
        var prompts = Set<String>()
        var counts: [Subject: [Int: Int]] = [:]
        try PracticeBank.read(from: url) { q in
            XCTAssertTrue(ids.insert(q.id).inserted)
            XCTAssertTrue(prompts.insert(q.fingerprint).inserted)
            XCTAssertFalse(q.solution.isEmpty)
            counts[q.subject, default: [:]][q.number, default: 0] += 1
            if Specifications.written(q.subject, number: q.number) {
                XCTAssertEqual(AnswerChecker.check("Моё решение", question: q), .selfCheck)
            } else {
                XCTAssertTrue(q.canGrade)
                XCTAssertEqual(AnswerChecker.check(try XCTUnwrap(q.answers.first), question: q), .correct)
                if !q.choices.isEmpty {
                    XCTAssertEqual(q.choices.filter { AnswerChecker.check($0, question: q) == .correct }.count, 1)
                }
            }
        }
        for subject in Subject.allCases {
            for number in Specifications.rules(subject).requiredNumbers {
                XCTAssertEqual(counts[subject]?[number], 50)
            }
        }
        XCTAssertEqual(ids.count, 3650)
    }

    func testQuickFiveAfterAlmostAllItemsSolved() throws {
        let bank = (1...6).map { Seed.generate(.mathematics, 6, $0) }
        let chosen = PracticeBank.quickSelection(bank, count: 5, solved: Set(bank.dropFirst().map(\.id)),
                                                id: \.id, decode: { $0 })
        XCTAssertEqual(chosen.first?.id, bank.first?.id)
        XCTAssertEqual(Set(chosen.map(\.id)).count, 5)
        var session = Session(title: "5 задач", mode: .direct, questions: chosen)
        for index in chosen.indices {
            let before = session
            session.index = index
            let q = session.question
            XCTAssertNotNil(session.record(q.answers[0], for: q, seconds: 1))
            XCTAssertNotEqual(before, session, "Смена состояния должна обновлять экран")
        }
        XCTAssertEqual(session.correct, 5)
    }
}
