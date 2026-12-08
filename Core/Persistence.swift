import Foundation
import SwiftData

@Model
final class BankRow {
    @Attribute(.unique) var id: String
    var signature: String
    var subject: String
    var year: Int
    var number: Int
    var topic: String
    @Attribute(.externalStorage) var payload: Data

    init(_ question: Question) throws {
        id = question.id
        signature = question.fingerprint
        subject = question.subject.rawValue
        year = question.year
        number = question.number
        topic = question.topic
        payload = try JSONEncoder().encode(question)
    }

    var question: Question? { try? JSONDecoder().decode(Question.self, from: payload) }
}

@Model
final class AttemptRow {
    @Attribute(.unique) var id: UUID
    var questionID: String
    var subject: String
    var number: Int
    var date: Date
    var outcome: String
    var seconds: Int
    var payload: Data

    init(_ attempt: Attempt) throws {
        id = attempt.id
        questionID = attempt.question.id
        subject = attempt.question.subject.rawValue
        number = attempt.question.number
        date = attempt.date
        outcome = attempt.verdict.rawValue
        seconds = attempt.seconds
        payload = try JSONEncoder().encode(attempt)
    }

    var attempt: Attempt? { try? JSONDecoder().decode(Attempt.self, from: payload) }
}

@Model
final class StoredValue {
    @Attribute(.unique) var key: String
    var payload: Data

    init(_ key: String, _ payload: Data) {
        self.key = key
        self.payload = payload
    }

    func decode<T: Decodable>(_ type: T.Type) -> T? {
        try? JSONDecoder().decode(type, from: payload)
    }
}

enum AppSchema: VersionedSchema {
    static var versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [BankRow.self, AttemptRow.self, StoredValue.self] }
}

enum AppMigrations: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [AppSchema.self] }
    static var stages: [MigrationStage] { [] }
}

enum BankInstaller {
    static func install(in container: ModelContainer) async throws {
        // Create and use a private context entirely within one synchronous worker task.
        try await Task.detached(priority: .userInitiated) {
            try Repository(context: ModelContext(container)).seed()
        }.value
    }
}

struct Repository {
    let context: ModelContext

    func value(_ key: String) throws -> StoredValue? {
        var query = FetchDescriptor<StoredValue>(predicate: #Predicate { $0.key == key })
        query.fetchLimit = 1
        return try context.fetch(query).first
    }

    func set<T: Encodable>(_ key: String, _ object: T) throws {
        let bytes = try JSONEncoder().encode(object)
        if let row = try value(key) { row.payload = bytes }
        else { context.insert(StoredValue(key, bytes)) }
    }

    func seed() throws {
        guard try value("seed-\(Seed.version)") == nil else { return }
        try transact {
            let sets = [RussianVariant.set, RussianVariantTwo.set, MathVariant.set, ComputingVariant.set]
            var query = FetchDescriptor<BankRow>()
            query.propertiesToFetch = [\.id]
            var ids = Set(try context.fetch(query).map(\.id))
            func insert(_ question: Question) throws {
                if ids.insert(question.id).inserted { context.insert(try BankRow(question)) }
            }
            guard let url = Bundle.main.url(forResource: "Practice", withExtension: "jsonl") else {
                throw CocoaError(.fileNoSuchFile)
            }
            try PracticeBank.read(from: url, insert: insert)
            for question in Seed.bank + sets.flatMap(\.questions) {
                try insert(question)
            }
            for exam in sets { try set("set-\(exam.id)", exam) }
            try set("seed-\(Seed.version)", true)
        }
    }

    func questions(subject: Subject, year: Int, number: Int? = nil, offset: Int = 0, limit: Int = 100) throws -> [Question] {
        let key = subject.rawValue
        var query = FetchDescriptor<BankRow>(
            sortBy: [SortDescriptor(\.number), SortDescriptor(\.id)]
        )
        if let number {
            query.predicate = #Predicate { $0.subject == key && $0.year == year && $0.number == number }
        } else {
            query.predicate = #Predicate { $0.subject == key && $0.year == year }
        }
        query.fetchOffset = offset
        query.fetchLimit = limit
        return try context.fetch(query).compactMap(\.question)
    }

    func trainingBank(subject: Subject, year: Int, number: Int? = nil) throws -> [Question] {
        var result: [Question] = []
        while true {
            let page = try questions(subject: subject, year: year, number: number, offset: result.count)
            result += page
            if page.count < 100 { return result }
        }
    }

    func add(_ questions: [Question], set: QuestionSet?) throws -> Int {
        var inserted = 0
        try transact {
            var members: [Question] = []
            for question in questions {
                let signature = question.fingerprint
                var query = FetchDescriptor<BankRow>(predicate: #Predicate { $0.signature == signature })
                query.fetchLimit = 1
                if let existing = try context.fetch(query).first?.question {
                    if !members.contains(where: { $0.id == existing.id }) { members.append(existing) }
                    continue
                }
                context.insert(try BankRow(question))
                members.append(question)
                inserted += 1
            }
            if var set, !members.isEmpty {
                set.questions = members
                try self.set("set-\(set.id)", set)
            }
        }
        return inserted
    }

    func save(session: Session, attempts: [Attempt] = []) throws {
        try transact {
            var reviews = try value("reviews")?.decode([String: ReviewState].self) ?? [:]
            for attempt in attempts {
                context.insert(try AttemptRow(attempt))
                let id = attempt.question.id
                if attempt.verdict == .incorrect || reviews[id] != nil {
                    reviews[id, default: ReviewState()].record(attempt.verdict, date: attempt.date)
                }
            }
            if !attempts.isEmpty { try set("reviews", reviews) }
            try set(session.mode == .exam ? "exam" : "session", session)
        }
    }

    func backup() throws -> ProgressBackup {
        let rows = try context.fetch(FetchDescriptor<AttemptRow>())
        return ProgressBackup(attempts: rows.compactMap(\.attempt),
                              reviews: try value("reviews")?.decode([String: ReviewState].self) ?? [:],
                              session: try value("session")?.decode(Session.self),
                              exam: try value("exam")?.decode(Session.self))
    }

    func restore(_ backup: ProgressBackup) throws {
        guard backup.version == 1, backup.attempts.allSatisfy({ $0.verdict != .invalid && $0.seconds >= 0 }),
              [backup.session, backup.exam].compactMap({ $0 }).allSatisfy({
                  $0.questions.indices.contains($0.index) && Set($0.questions.map(\.id)).count == $0.questions.count
              })
        else { throw CocoaError(.fileReadCorruptFile) }
        try transact {
            var existing = Set(try context.fetch(FetchDescriptor<AttemptRow>()).map(\.id))
            for attempt in backup.attempts where existing.insert(attempt.id).inserted {
                context.insert(try AttemptRow(attempt))
            }
            var reviews = try value("reviews")?.decode([String: ReviewState].self) ?? [:]
            reviews.merge(backup.reviews) { current, imported in current.due >= imported.due ? current : imported }
            try set("reviews", reviews)
            for session in [backup.session, backup.exam].compactMap({ $0 }) {
                let key = session.mode == .exam ? "exam" : "session"
                let current = try value(key)?.decode(Session.self)
                if current == nil || current?.finished != nil && session.finished == nil {
                    try set(key, session)
                }
            }
        }
    }

    func resetProgress() throws {
        try transact {
            try context.delete(model: AttemptRow.self)
            for key in ["session", "exam", "reviews"] {
                if let row = try value(key) { context.delete(row) }
            }
        }
    }

    func transact(_ work: () throws -> Void) throws {
        do {
            try work()
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
