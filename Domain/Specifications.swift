import Foundation

enum Specifications {
    static let source = URL(string: "https://fipi.ru/ege/demoversii-specifikacii-kodifikatory")!

    static func topics(_ subject: Subject) -> [String] {
        switch subject {
        case .russian:
            ["Связь предложений в тексте", "Лексический анализ", "Стилистика", "Ударения", "Паронимы", "Лексическая сочетаемость",
             "Формы слов", "Синтаксические нормы", "Правописание корней", "Приставки, ъ и ь", "Суффиксы", "Глаголы и причастия",
             "НЕ и НИ", "Слитное, дефисное и раздельное написание", "Н и НН", "Однородные члены и сложные предложения",
             "Обособление", "Вводные конструкции и обращения", "Сложное предложение", "Разные виды связи", "Пунктуационный анализ",
             "Средства выразительности", "Содержание текста", "Виды информации", "Лексика и фразеология", "Связь предложений", "Сочинение"]
        case .mathematics:
            ["Планиметрия", "Векторы", "Стереометрия", "Вероятность", "Сложные вероятности", "Уравнения",
             "Преобразование выражений", "Производные", "Математическое моделирование", "Текстовые задачи",
             "Функции и графики", "Исследование функций", "Уравнение с развёрнутым решением", "Пространственная геометрия",
             "Неравенства", "Прикладная задача", "Планиметрия с доказательством", "Параметры", "Доказательство и контрпримеры"]
        case .computerScience:
            ["Информационные модели", "Таблицы истинности", "Базы данных", "Кодирование", "Исполнение алгоритмов",
             "Результаты работы алгоритмов", "Объём графики и звука", "Количество информации", "Электронные таблицы",
             "Текстовый поиск", "Информационный объём", "Исполнитель", "Маска подсети", "Системы счисления", "Логика",
             "Рекурсия", "Числовые последовательности", "Обработка данных в таблицах", "Логические игры", "Стратегии игр",
             "Стратегии игр", "Многопроцессорные системы", "Анализ алгоритмов", "Обработка строк", "Обработка целых чисел",
             "Сортировка", "Анализ данных"]
        }
    }

    static func rules(_ subject: Subject) -> ExamRules {
        let points: [Int]
        let minutes: Int
        switch subject {
        case .russian:
            points = (1...27).map { $0 == 27 ? 22 : [8, 22].contains($0) ? 2 : 1 }
            minutes = 210
        case .mathematics:
            points = Array(repeating: 1, count: 12) + [2, 3, 2, 2, 3, 4, 4]
            minutes = 235
        case .computerScience:
            points = Array(repeating: 1, count: 25) + [2, 2]
            minutes = 235
        }
        let numbers = Array(1...points.count)
        return ExamRules(year: 2027, requiredNumbers: numbers, durationMinutes: minutes,
                         points: Dictionary(uniqueKeysWithValues: zip(numbers, points)), source: source)
    }

    static func partialPoints(for question: Question, input: String) -> Int {
        guard question.year == 2027, question.canGrade else { return 0 }
        if question.subject == .russian && [8, 22].contains(question.number) && question.kind == .digits,
           let actual = AnswerChecker.normalize(input, kind: .digits) {
            return question.answers.contains { answer in
                let expected = Array(answer.trimmingCharacters(in: .whitespacesAndNewlines))
                let submitted = Array(actual)
                guard submitted.count <= expected.count else { return false }
                let differences = zip(expected, submitted).filter { $0.0 != $0.1 }.count + expected.count - submitted.count
                return (1...2).contains(differences)
            } ? 1 : 0
        }
        if question.subject == .computerScience && [26, 27].contains(question.number) && question.kind == .integerPair {
            let actual = AnswerChecker.pair(input, allowMissing: true)
            guard !actual.isEmpty else { return 0 }
            return question.answers.contains { answer in
                let expected = AnswerChecker.pair(answer)
                guard expected.count == 2, actual.count == 2 else { return false }
                return actual[0] == expected[0] || actual[1] == expected[1] ||
                    actual[0] == expected[1] && actual[1] == expected[0]
            } ? 1 : 0
        }
        return 0
    }

    static func written(_ subject: Subject, number: Int) -> Bool {
        subject == .russian && number == 27 || subject == .mathematics && (13...19).contains(number)
    }
}
