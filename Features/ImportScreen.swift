import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ImportScreen: View {
    var asExam = false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var subject = Subject.russian
    @State private var year = 2027
    @State private var picker = false
    @State private var busy = false
    @State private var drafts: [ImportService.Draft] = []
    @State private var title = ""
    @State private var rules: ExamRules?
    @State private var confirmedRules = false
    @State private var permission = false
    @State private var issue: String?
    @State private var saved: Int?
    @State private var selectedYear = true
    private var motion = AppMotion()

    init(asExam: Bool = false) { self.asExam = asExam }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Предмет по умолчанию", selection: $subject) {
                        ForEach(Subject.allCases) { Text($0.title).tag($0) }
                    }
                    .groupedRow()

                    Toggle("Привязать к экзаменационному году", isOn: Binding(get: { selectedYear }, set: { next in
                        withAnimation(motion.change) { selectedYear = next }
                    }))
                    .groupedRow()

                    if selectedYear {
                        Stepper("Год: \(String(year))", value: $year, in: 2000...2100).groupedRow()
                    }

                    Button {
                        picker = true
                    } label: {
                        Row(title: "Выбрать файл или папку", icon: "folder.fill", isAction: true)
                    }
                    .buttonStyle(PressButtonStyle())
                    .disabled(busy)
                    .groupedRow()

                    if busy {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Извлекаем задания…")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                        .groupedRow()
                    }
                } header: { Text("Исходный файл") }

                if !drafts.isEmpty {
                    Section {
                        if asExam { TextField("Название варианта", text: $title).groupedRow() }
                        ForEach($drafts) { $draft in
                            NavigationLink {
                                ImportEditor(question: $draft.question)
                            } label: {
                                Row(
                                    title: draft.question.topic,
                                    subtitle: String(draft.question.prompt.prefix(80)),
                                    badgeText: "\(draft.question.number)",
                                    color: draft.question.canGrade ? ThemeManager.success : draft.question.subject.color,
                                    detail: draft.question.canGrade ? "Ключ" : "Черновик",
                                    detailColor: draft.question.canGrade ? ThemeManager.success : nil,
                                    boldTitle: true
                                )
                            }
                            .groupedRow()
                        }
                        .onDelete { offsets in
                            withAnimation(motion.change) { drafts.remove(atOffsets: offsets) }
                        }

                        Button {
                            let number = min(999, (drafts.map { $0.question.number }.max() ?? 0) + 1)
                            let item = Question(subject: subject, year: selectedYear ? year : 0, number: number,
                                                topic: "Импортированное задание", prompt: "", kind: .text, source: title)
                            withAnimation(motion.change) {
                                drafts.append(ImportService.Draft(question: item))
                            }
                        } label: {
                            Row(title: "Добавить задание вручную", icon: "plus.circle.fill", isAction: true)
                        }
                        .buttonStyle(PressButtonStyle())
                        .groupedRow()

                        if asExam, let rules {
                            Toggle("Схема и шкала сверены с источником", isOn: $confirmedRules).groupedRow()
                            Text(rules.source.absoluteString).font(.footnote).foregroundStyle(.secondary).groupedRow()
                        }

                        Toggle("У меня есть право на локальное использование материалов", isOn: $permission)
                            .groupedRow()

                        Button {
                            save()
                        } label: {
                            Row(title: "Сохранить проверенный набор", icon: "checkmark.circle.fill", isAction: true)
                        }
                        .buttonStyle(PressButtonStyle())
                        .disabled(!permission)
                        .groupedRow()
                    } header: { Text("Предпросмотр (\(drafts.count))") } footer: {
                        Text("Откройте каждое задание, чтобы исправить распознавание и подтвердить ключ. Неподтверждённые ответы доступны для самопроверки.")
                    }
                }
            }
            .grouped()
            .navigationTitle(asExam ? "Импорт варианта" : "Импорт заданий")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            .fileImporter(isPresented: $picker, allowedContentTypes: [.json, .commaSeparatedText, .plainText, .pdf, .image, .folder]) { result in
                switch result {
                case .success(let url): load(url)
                case .failure(let error): issue = error.localizedDescription
                }
            }
            .alert("Импорт завершён", isPresented: Binding(get: { saved != nil }, set: { if !$0 { saved = nil } })) {
                Button("Готово") { dismiss() }
            } message: { Text("Новых заданий: \(saved ?? 0). Совпадения объединены с имеющимся банком.") }
            .modifier(ErrorNotice(issue: $issue))
        }
    }

    private func load(_ url: URL) {
        let subject = subject
        let year = selectedYear ? year : 0
        withAnimation(motion.change) { busy = true }
        Task {
            defer { withAnimation(motion.change) { busy = false } }
            do {
                let material = try await Task.detached(priority: .userInitiated) {
                    try ImportService.scan(url, subject: subject, year: year)
                }.value
                withAnimation(motion.reveal) {
                    drafts = material.drafts
                    title = material.title
                    rules = material.rules
                    confirmedRules = false
                    permission = false
                }
            } catch { issue = error.localizedDescription }
        }
    }

    private func save() {
        let questions = drafts.map { draft in
            var item = draft.question
            item.permission = "Пользователь подтвердил право локального использования"
            item.verified = item.canGrade
            item.updated = Date()
            return item
        }
        guard questions.allSatisfy({
            !$0.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.number > 0 && (0...2100).contains($0.year)
        }) else {
            issue = "Проверьте номера, год и заполните условия."
            return
        }
        guard !asExam || Set(questions.map(\.subject)).count == 1 && Set(questions.map(\.year)).count == 1 else {
            issue = "Вариант должен относиться к одному предмету и году."
            return
        }
        let officialRules = questions.first.flatMap { first -> ExamRules? in
            guard first.year == 2027 else { return nil }
            var candidate = Specifications.rules(first.subject)
            guard candidate.valid(for: questions),
                  questions.allSatisfy({ ($0.kind == .written) == Specifications.written($0.subject, number: $0.number) })
            else { return nil }
            if confirmedRules, let imported = rules, imported.year == candidate.year,
               imported.points == candidate.points, imported.durationMinutes == candidate.durationMinutes,
               let scale = imported.scale {
                let maximum = candidate.points.values.reduce(0, +)
                let ordered = (0...maximum).compactMap { scale[$0] }
                if ordered.count == maximum + 1,
                   ordered.allSatisfy({ (0...100).contains($0) }),
                   ordered == ordered.sorted() {
                    candidate.scale = scale
                }
            }
            return candidate
        }
        if confirmedRules && rules?.valid(for: questions) != true {
            issue = "Схема варианта не совпадает с заданиями."
            return
        }
        do {
            saved = try Repository(context: context).add(questions, set: asExam ? QuestionSet(
                title: title.isEmpty ? "Импортированный вариант" : title, questions: questions, rules: officialRules ?? (confirmedRules ? rules : nil)
            ) : nil)
        } catch { issue = error.localizedDescription }
    }
}

struct ImportEditor: View {
    @Binding var question: Question

    var body: some View {
        List {
            Section {
                Picker("Предмет", selection: $question.subject) {
                    ForEach(Subject.allCases) { Text($0.title).tag($0) }
                }.groupedRow()
                Stepper("Год: \(question.year == 0 ? "Без года" : String(question.year))", value: $question.year, in: 0...2100).groupedRow()
                Stepper("Номер: \(question.number)", value: $question.number, in: 1...999).groupedRow()
                TextField("Тема", text: $question.topic).groupedRow()
                TextField("Условие", text: $question.prompt, axis: .vertical).lineLimit(5...16).groupedRow()
                AttachmentList(names: question.attachments).groupedRow()
            }
            Section {
                Picker("Формат", selection: $question.kind) {
                    ForEach(AnswerKind.allCases, id: \.self) { Text($0.title).tag($0) }
                }.groupedRow()
                TextField("Ответы через |", text: Binding(get: { question.answers.joined(separator: "|") }, set: {
                    question.answers = $0.components(separatedBy: "|")
                    question.verified = false
                })).groupedRow()
                Toggle("Учитывать регистр букв", isOn: $question.caseSensitive).groupedRow()
                Toggle("Ключ проверен вручную", isOn: $question.verified).groupedRow()
                TextField("Решение или критерии", text: Binding(get: { question.solution.joined(separator: "\n") }, set: {
                    question.solution = $0.components(separatedBy: .newlines)
                }), axis: .vertical).lineLimit(3...12).groupedRow()
                TextField("Подсказка", text: $question.hint, axis: .vertical).groupedRow()
            } header: { Text("Проверка") }
            Section {
                TextField("Источник", text: $question.source).groupedRow()
                TextField("Ссылка", text: Binding(get: { question.sourceURL?.absoluteString ?? "" }, set: {
                    question.sourceURL = URL(string: $0)
                }))
                .textInputAutocapitalization(.never).keyboardType(.URL).groupedRow()
            }
        }
        .grouped()
        .navigationTitle("Задание № \(question.number)")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: question.kind) { _, _ in question.verified = false }
        .onChange(of: question.caseSensitive) { _, _ in question.verified = false }
    }
}
