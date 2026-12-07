import SwiftUI

struct TheoryEntry: Identifiable {
    let subject: Subject
    let number: Int
    let title: String
    let rule: String
    let example: String
    var id: String { "\(subject.rawValue)-\(title)" }

    static let all: [TheoryEntry] = [
        .init(subject: .russian, number: 4, title: "Ударения", rule: "Ударение может различать формы и значения. Для спорных слов обращайтесь к орфоэпическому словарю.", example: "договОр, каталОг, звонИт, свЁкла"),
        .init(subject: .russian, number: 5, title: "Паронимы", rule: "Паронимы близки по звучанию, но различаются значением и сочетаемостью.", example: "Эффектная выставка производит впечатление. Эффективный способ достигает цели."),
        .init(subject: .russian, number: 7, title: "Формы слов", rule: "Формы родительного множественного числа зависят от слова. Проверяйте их по словарю.", example: "Пара чулок, пара носков."),
        .init(subject: .russian, number: 9, title: "Чередование в корнях", rule: "В корне кас/кос гласная зависит от суффикса: а пишется перед -а-, о — в остальных случаях.", example: "Касаться, коснуться."),
        .init(subject: .russian, number: 16, title: "Однородные члены", rule: "При повторяющемся союзе и между однородными членами ставятся запятые.", example: "На столе лежали и яблоки, и груши, и сливы."),
        .init(subject: .russian, number: 17, title: "Обособление", rule: "Распространённое согласованное определение после определяемого существительного обычно обособляется.", example: "Тропинка, заросшая травой, вела к реке."),
        .init(subject: .russian, number: 22, title: "Средства выразительности", rule: "Сравнение сопоставляет предметы или явления по общему признаку. Олицетворение переносит свойства живого на неживое.", example: "Снег блестел, как серебро. Ветер шептал."),
        .init(subject: .mathematics, number: 1, title: "Планиметрия", rule: "Теорема Пифагора: $c^2=a^2+b^2$, где c — гипотенуза.", example: "Для катетов 3 и 4 гипотенуза равна $\\sqrt{9+16}=5$."),
        .init(subject: .mathematics, number: 3, title: "Стереометрия", rule: "Объём призмы равен произведению площади её основания на высоту.", example: "Для площади основания 12 и высоты 5 объём равен 60."),
        .init(subject: .mathematics, number: 4, title: "Вероятность", rule: "Для конечного пространства равновероятных исходов $P(A)=\\frac{m}{n}$, где m — число благоприятных исходов.", example: "У правильного кубика вероятность выпасть шестёркой — $\\frac{1}{6}$."),
        .init(subject: .mathematics, number: 6, title: "Уравнения", rule: "К обеим частям равенства можно прибавить одно число или умножить их на одно ненулевое число.", example: "$3x-2=10$ равносильно $3x=12$, откуда $x=4$."),
        .init(subject: .mathematics, number: 8, title: "Производные", rule: "Для положительного целого n производная $x^n$ равна $nx^{n-1}$. Производная суммы равна сумме производных.", example: "Для $f(x)=x^2+5x$ получаем $f'(x)=2x+5$."),
        .init(subject: .mathematics, number: 13, title: "Тригонометрия", rule: "Используйте единичную окружность и периодичность. Синус и косинус имеют период $2\\pi$.", example: "$\\sin 30^\\circ=\\frac{1}{2}$."),
        .init(subject: .mathematics, number: 15, title: "Рациональные неравенства", rule: "Отметьте нули числителя и знаменателя. Проверьте знак на каждом интервале и исключите нули знаменателя.", example: "$1/(x-2)>0$ при $x>2$."),
        .init(subject: .mathematics, number: 16, title: "Финансовые задачи", rule: "Проценты за каждый период начисляются на остаток долга, указанный условиями задачи.", example: "При ставке 10% и остатке 120 000 рублей начислится 12 000 рублей."),
        .init(subject: .computerScience, number: 2, title: "Логика", rule: "Конъюнкция истинна, когда истинны оба высказывания. Дизъюнкция истинна, когда истинно хотя бы одно.", example: "Для A = 1 и B = 0 значение A И B равно 0, а A ИЛИ B равно 1."),
        .init(subject: .computerScience, number: 4, title: "Кодирование", rule: "В одном байте восемь бит. При фиксированной длине слова объём в битах равен произведению длины кода на число символов.", example: "16 символов по 3 бита занимают 48 бит, или 6 байт."),
        .init(subject: .computerScience, number: 6, title: "Алгоритмы и Python", rule: "range(n) создаёт последовательность целых от 0 до n − 1. В цикле обновляйте накопитель для каждого элемента.", example: "```python\ns = 0\nfor i in range(4):\n    s += i\nprint(s)  # 6\n```"),
        .init(subject: .computerScience, number: 8, title: "Комбинаторика", rule: "Если для каждой позиции есть k независимых вариантов, n позиций дают $k^n$ строк.", example: "Четыре двоичных разряда дают $2^4=16$ строк."),
        .init(subject: .computerScience, number: 9, title: "Таблицы", rule: "Относительная ссылка меняется при копировании формулы, абсолютная сохраняется. Знак доллара фиксирует столбец или строку.", example: "При копировании на строку ниже A1 станет A2. Абсолютная ссылка останется прежней."),
        .init(subject: .computerScience, number: 14, title: "Системы счисления", rule: "Вес разряда с номером k справа равен $b^k$, где b — основание, а крайний правый разряд имеет номер 0.", example: "$1011_2=8+2+1=11$."),
        .init(subject: .computerScience, number: 17, title: "Работа с файлами", rule: "Текстовый файл удобно обрабатывать построчно, преобразуя каждую запись в нужный тип.", example: "```python\nwith open('data.txt', encoding='utf-8') as file:\n    values = [int(line) for line in file if line.strip()]\n```")
    ]
}

struct TheoryScreen: View {
    var subject: Subject? = nil
    var number: Int? = nil
    var cards = false
    @AppStorage("haptics") private var haptics = true
    @State private var search = ""
    @State private var onlyFavorites = false
    @AppStorage("theoryFavorites") private var favorites = ""
    private var motion = AppMotion()

    init(subject: Subject? = nil, number: Int? = nil, cards: Bool = false) {
        self.subject = subject
        self.number = number
        self.cards = cards
    }

    private var entries: [TheoryEntry] {
        TheoryEntry.all.filter { entry in
            let matchesTopic = (subject == nil || entry.subject == subject) && (number == nil || entry.number == number)
            let matchesFavorite = !onlyFavorites || isFavorite(entry)
            let text = "\(entry.title) \(entry.rule) \(entry.example)"
            return matchesTopic && matchesFavorite && (search.isEmpty || text.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        List {
            if entries.isEmpty {
                ContentUnavailableView("Темы не найдены", systemImage: "book.closed").groupedRow()
            }
            ForEach(Subject.allCases) { group in
                let items = entries.filter { $0.subject == group }
                if !items.isEmpty {
                    Section {
                        ForEach(items) { entry in
                            theoryRow(entry)
                        }
                    } header: { Text(group.title) }
                }
            }
        }
        .grouped()
        .animation(motion.change, value: onlyFavorites)
        .animation(motion.change, value: favorites)
        .searchable(text: $search, prompt: "Поиск по справочнику")
        .navigationTitle(cards ? "Карточки" : "Теория и формулы")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: onlyFavorites) { _, _ in haptics }
        .toolbar {
            Button {
                withAnimation(motion.change) { onlyFavorites.toggle() }
            } label: {
                Label("Избранное", systemImage: onlyFavorites ? "star.fill" : "star")
            }
            .accessibilityAddTraits(onlyFavorites ? .isSelected : [])
        }
    }

    private func theoryRow(_ entry: TheoryEntry) -> some View {
        let favorite = isFavorite(entry)
        return NavigationLink {
            TheoryDetail(entry: entry, flip: cards)
        } label: {
            Row(title: entry.title, subtitle: "Задание № \(entry.number)",
                icon: favorite ? "star.fill" : nil,
                badgeText: favorite ? nil : "\(entry.number)",
                color: favorite ? ThemeManager.warning : entry.subject.color, boldTitle: true)
        }
        .swipeActions {
            Button(favorite ? "Убрать" : "В избранное", systemImage: favorite ? "star.slash" : "star.fill") {
                toggle(entry)
            }
            .tint(ThemeManager.warning)
        }
        .groupedRow()
    }

    private func isFavorite(_ entry: TheoryEntry) -> Bool { favorites.components(separatedBy: "|").contains(entry.id) }
    private func toggle(_ entry: TheoryEntry) {
        var ids = Set(favorites.split(separator: "|").map(String.init))
        if !ids.insert(entry.id).inserted { ids.remove(entry.id) }
        withAnimation(motion.change) {
            favorites = ids.sorted().joined(separator: "|")
        }
    }
}

struct TheoryDetail: View {
    let entry: TheoryEntry
    let flip: Bool
    @AppStorage("haptics") private var haptics = true
    @State private var revealed = false
    private var motion = AppMotion()

    init(entry: TheoryEntry, flip: Bool) {
        self.entry = entry
        self.flip = flip
    }

    var body: some View {
        List {
            Section {
                TelegramHeroHeader(
                    monogram: "\(entry.number)",
                    avatarColor: entry.subject.color,
                    value: entry.title,
                    statusText: entry.subject.title,
                    statusIcon: "book.closed.fill",
                    statusColor: entry.subject.color,
                    caption: flip ? "Режим флеш-карточки" : "Шпаргалка по заданию № \(entry.number)",
                    captionIcon: "sparkles"
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }

            if !flip || revealed {
                Section {
                    RichText(entry.rule)
                        .padding(.vertical, 4)
                        .groupedRow()
                } header: { Text("Правило") }

                Section {
                    RichText(entry.example)
                        .padding(.vertical, 4)
                        .groupedRow()
                } header: { Text("Пример") }
            } else {
                Section {
                    Button {
                        withAnimation(motion.reveal) { revealed = true }
                    } label: {
                        Row(title: "Показать правило и пример", icon: "eye.fill", isAction: true)
                    }
                    .buttonStyle(PressButtonStyle())
                    .groupedRow()
                }
            }

            Section {
                NavigationLink { SubjectScreen(subject: entry.subject) } label: {
                    Row(title: "Перейти к заданиям по предмету", icon: "pencil", color: entry.subject.color, boldTitle: true)
                }
                .groupedRow()
            }
        }
        .grouped()
        .navigationTitle(entry.title)
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: revealed) { _, isRevealed in haptics && isRevealed }
    }
}
