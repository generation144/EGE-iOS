import Foundation

enum PracticeBank {
    static func read(from url: URL, insert: (Question) throws -> Void) throws {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let decoder = JSONDecoder()
        var start = data.startIndex
        while start < data.endIndex {
            let end = data[start...].firstIndex(of: 10) ?? data.endIndex
            if end > start {
                try insert(decoder.decode(Question.self, from: data[start..<end]))
            }
            start = end == data.endIndex ? end : data.index(after: end)
        }
    }

    static func quickSelection<Row>(_ rows: [Row], count: Int, solved: Set<String>,
                                    id: (Row) -> String, decode: (Row) -> Question?) -> [Question] {
        guard count > 0 else { return [] }
        var selected: [Question] = []
        let shuffled = rows.shuffled()
        for previouslySolved in [false, true] {
            for row in shuffled where solved.contains(id(row)) == previouslySolved {
                guard let question = decode(row), question.canGrade else { continue }
                selected.append(question)
                if selected.count == count { return selected }
            }
        }
        return selected
    }
}
