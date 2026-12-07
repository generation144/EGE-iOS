import Foundation

enum ImportParser {
    enum Failure: LocalizedError {
        case invalidTable
        var errorDescription: String? {
            "CSV должен содержать колонку prompt или условие. Проверьте разделители и кавычки."
        }
    }

    static func decodeQuestions(_ data: Data, subject: Subject, year: Int, label: String) throws -> [Question] {
        let decoder = JSONDecoder()
        if let full = try? decoder.decode([Question].self, from: data) { return full }
        struct Input: Decodable {
            var subject: Subject?
            var year: Int?
            var number: Int?
            var topic: String?
            var prompt: String
            var kind: AnswerKind?
            var answers: [String]?
            var solution: [String]?
            var hint: String?
            var choices: [String]?
            var source: String?
            var sourceURL: URL?
            var diagram: Diagram?
        }
        let inputs = try decoder.decode([Input].self, from: data)
        return inputs.enumerated().map { index, input in
            Question(subject: input.subject ?? subject, year: input.year ?? year, number: input.number ?? index + 1,
                     topic: input.topic ?? "Импортированное задание", prompt: input.prompt, kind: input.kind ?? .text,
                     answers: input.answers ?? [], solution: input.solution ?? [], hint: input.hint ?? "",
                     choices: input.choices ?? [], source: input.source ?? label, sourceURL: input.sourceURL,
                     diagram: input.diagram)
        }
    }

    static func parseText(_ plain: String, subject: Subject, year: Int, label: String) -> [Question] {
        let numbered = #/^\s*([0-9]{1,3})(?:[.)]|\s*[:—]|$)\s*(.*)$/#
        let explicit = #/^\s*(?:Задание|задание)\s*№?\s*([0-9]{1,3})(?:[.):—]|\s|$)\s*(.*)$/#
        let keyRow = #/^\s*([0-9]{1,3})(?:\s*[.|:;]\s*|\s+)(\S.*)$/#
        var groups: [(Int, [String])] = []
        var current = (1, [String]())
        var keys: [Int: [String]] = [:]
        var keySection = false
        let lines = plain.components(separatedBy: .newlines)
        let hasExplicit = lines.contains { $0.wholeMatch(of: explicit) != nil }
        for line in lines {
            let compact = line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if ["ответы", "ответы:", "ключ ответов", "ключ ответов:"].contains(compact) {
                keySection = true
                continue
            }
            if keySection {
                if let match = line.wholeMatch(of: keyRow), let number = Int(match.1) {
                    keys[number, default: []].append(String(match.2))
                }
                continue
            }
            let match = line.wholeMatch(of: explicit) ?? (hasExplicit ? nil : line.wholeMatch(of: numbered))
            if let match, let number = Int(match.1), number > 0 {
                if current.1.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) &&
                    (!groups.isEmpty || current.0 != number || !hasExplicit) {
                    groups.append(current)
                }
                current = (number, [String(match.2)])
            } else { current.1.append(line) }
        }
        if !current.1.isEmpty { groups.append(current) }
        if groups.isEmpty { groups = [(1, [])] }
        let detected: Subject
        let lower = plain.prefix(300).lowercased()
        if lower.contains("русский язык") { detected = .russian }
        else if lower.contains("информатика") { detected = .computerScience }
        else if lower.contains("математика") { detected = .mathematics }
        else { detected = subject }
        return groups.map { number, lines in
            var prompt: [String] = []
            var answers: [String] = []
            var solution: [String] = []
            var inSolution = false
            for line in lines {
                let stripped = line.trimmingCharacters(in: .whitespaces)
                if stripped.lowercased().hasPrefix("ответ:") {
                    let answer = stripped.dropFirst("ответ:".count).trimmingCharacters(in: .whitespaces)
                    if !answer.isEmpty { answers.append(answer) }
                } else if stripped.lowercased().hasPrefix("решение:") {
                    inSolution = true
                    solution.append(String(stripped.dropFirst("решение:".count)))
                } else if inSolution { solution.append(line) }
                else { prompt.append(line) }
            }
            let topics = Specifications.topics(detected)
            let official = year == 2027 && topics.indices.contains(number - 1)
            let topic = official ? topics[number - 1] : "Импортированное задание"
            let kind: AnswerKind
            if official && Specifications.written(detected, number: number) { kind = .written }
            else if official && detected == .russian && [8, 22].contains(number) { kind = .digits }
            else if official && detected == .russian && [2, 3, 4, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 23, 24, 26].contains(number) { kind = .unordered }
            else if official && detected == .computerScience && [26, 27].contains(number) { kind = .integerPair }
            else { kind = .text }
            return Question(subject: detected, year: year, number: number, topic: topic,
                            prompt: prompt.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines),
                            kind: kind, answers: answers.isEmpty ? keys[number, default: []] : answers, solution: solution.filter { !$0.isEmpty }, source: label)
        }
    }

    static func parseCSV(_ string: String, subject: Subject, year: Int, label: String) throws -> [Question] {
        let header = string.prefix(while: { !$0.isNewline })
        let delimiter: Character = header.contains(";") ? ";" : ","
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var iterator = Array(string.replacingOccurrences(of: "\u{FEFF}", with: "")).makeIterator()
        var pending = iterator.next()
        while let character = pending {
            pending = iterator.next()
            if character == "\"" {
                if quoted && pending == "\"" {
                    field.append(character)
                    pending = iterator.next()
                } else { quoted.toggle() }
            } else if !quoted && (character == delimiter || character.isNewline) {
                row.append(field)
                field = ""
                if character.isNewline { rows.append(row); row = [] }
            } else { field.append(character) }
        }
        guard !quoted else { throw Failure.invalidTable }
        row.append(field)
        rows.append(row)
        guard let keys = rows.first?.map({ $0.lowercased().trimmingCharacters(in: .whitespaces) }),
              keys.contains("prompt") || keys.contains("условие") else { throw Failure.invalidTable }
        return rows.dropFirst().enumerated().compactMap { index, values in
            let fields = Dictionary(zip(keys, values), uniquingKeysWith: { first, _ in first })
            guard let prompt = fields["prompt"] ?? fields["условие"], !prompt.isEmpty else { return nil }
            return Question(subject: fields["subject"].flatMap(Subject.init(rawValue:)) ?? subject,
                            year: fields["year"].flatMap(Int.init) ?? year,
                            number: fields["number"].flatMap(Int.init) ?? index + 1,
                            topic: fields["topic"] ?? "Импортированное задание", prompt: prompt,
                            kind: fields["kind"].flatMap(AnswerKind.init(rawValue:)) ?? .text,
                            answers: (fields["answer"] ?? fields["ответ"] ?? "").split(separator: "|").map(String.init),
                            solution: [fields["solution"] ?? fields["решение"] ?? ""].filter { !$0.isEmpty }, source: fields["source"] ?? label)
        }
    }

}
