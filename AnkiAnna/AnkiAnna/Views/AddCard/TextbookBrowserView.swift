import SwiftUI
import SwiftData

/// Three-level textbook browser: Grade → Lessons → Characters
/// Embedded in AddCardView as "课本字库" entry
struct TextbookBrowserView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        List {
            ForEach(TextbookDataProvider.Grade.allCases, id: \.rawValue) { grade in
                Section(grade.displayName) {
                    ForEach(TextbookDataProvider.Semester.allCases, id: \.rawValue) { semester in
                        NavigationLink {
                            LessonListView(grade: grade, semester: semester)
                        } label: {
                            Label(
                                "\(grade.displayName)\(semester.displayName)",
                                systemImage: "book"
                            )
                        }
                    }
                }
            }
        }
        .navigationTitle("课本字库")
    }
}

// MARK: - Lesson List

struct LessonListView: View {
    let grade: TextbookDataProvider.Grade
    let semester: TextbookDataProvider.Semester
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TextbookSupplement.createdAt) private var supplements: [TextbookSupplement]

    private var lessons: [TextbookDataProvider.TextbookLesson] {
        TextbookDataProvider.loadLessons(grade: grade, semester: semester, modelContext: modelContext)
    }

    var body: some View {
        List {
            ForEach(lessons, id: \.lesson) { lesson in
                NavigationLink {
                    LessonCharactersView(
                        grade: grade, semester: semester, lesson: lesson
                    )
                } label: {
                    HStack {
                        Text(lesson.displayLabel)
                        Spacer()
                        Text("\(lesson.characters.count) 字")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("\(grade.displayName)\(semester.displayName)")
    }
}

// MARK: - Lesson Characters

struct LessonCharactersView: View {
    let grade: TextbookDataProvider.Grade
    let semester: TextbookDataProvider.Semester
    let lesson: TextbookDataProvider.TextbookLesson
    @Environment(\.modelContext) private var modelContext
    @Query private var existingCards: [Card]
    @Query(sort: \TextbookSupplement.createdAt) private var supplements: [TextbookSupplement]
    @State private var addedChars: Set<String> = []
    @State private var editingCharacter: TextbookDataProvider.TextbookCharacter?
    @State private var isPresentingSupplementEditor = false

    init(grade: TextbookDataProvider.Grade,
         semester: TextbookDataProvider.Semester,
         lesson: TextbookDataProvider.TextbookLesson) {
        self.grade = grade
        self.semester = semester
        self.lesson = lesson
        self._existingCards = Query(sort: \Card.createdAt)
        self._supplements = Query(sort: \TextbookSupplement.createdAt)
    }

    private var existingAnswers: Set<String> {
        Set(existingCards.map(\.answer))
    }

    private var mergedLesson: TextbookDataProvider.TextbookLesson {
        TextbookDataProvider.loadLessons(grade: grade, semester: semester, modelContext: modelContext)
            .first(where: { $0.lesson == lesson.lesson }) ?? lesson
    }

    var body: some View {
        List {
            Section {
                Button {
                    addAllCharacters()
                } label: {
                    Label("全部加入卡片库", systemImage: "plus.circle.fill")
                }
                .disabled(allAdded)
                .accessibilityIdentifier("addAllButton")
            }

            Section("生字") {
                ForEach(mergedLesson.characters, id: \.char) { char in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(char.char)
                                .font(.title)
                            Text(char.words.joined(separator: "、"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if hasSupplement(for: char.char) {
                                Text("手动补充")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                            }
                        }
                        Spacer()
                        Button {
                            editingCharacter = char
                            isPresentingSupplementEditor = true
                        } label: {
                            Image(systemName: "square.and.pencil")
                                .foregroundStyle(.orange)
                        }
                        .accessibilityIdentifier("edit-\(char.char)")
                        if isAdded(char.char) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .accessibilityIdentifier("added-\(char.char)")
                        } else {
                            Button {
                                addCharacter(char)
                            } label: {
                                Image(systemName: "plus.circle")
                                    .foregroundStyle(.blue)
                            }
                            .accessibilityIdentifier("add-\(char.char)")
                        }
                    }
                }
            }
        }
        .navigationTitle(lesson.displayLabel)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editingCharacter = nil
                    isPresentingSupplementEditor = true
                } label: {
                    Label("补充", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $isPresentingSupplementEditor) {
            TextbookSupplementEditorView(
                grade: grade,
                semester: semester,
                lesson: mergedLesson,
                existingCharacter: editingCharacter,
                existingSupplement: editingCharacter.flatMap { supplement(for: $0.char) }
            )
        }
    }

    private var allAdded: Bool {
        mergedLesson.characters.allSatisfy { isAdded($0.char) }
    }

    private func isAdded(_ char: String) -> Bool {
        existingAnswers.contains(char) || addedChars.contains(char)
    }

    private func addCharacter(_ char: TextbookDataProvider.TextbookCharacter) {
        let added = TextbookSeeder.addCharacterToLibrary(
            char, grade: grade, semester: semester,
            lesson: lesson.lesson, lessonTitle: lesson.title,
            modelContext: modelContext
        )
        if added {
            addedChars.insert(char.char)
        }
    }

    private func addAllCharacters() {
        for char in mergedLesson.characters where !isAdded(char.char) {
            addCharacter(char)
        }
    }

    private func supplement(for char: String) -> TextbookSupplement? {
        supplements.first {
            $0.grade == grade.rawValue &&
            $0.semester == semester.rawValue &&
            $0.lesson == lesson.lesson &&
            $0.char == char
        }
    }

    private func hasSupplement(for char: String) -> Bool {
        supplement(for: char) != nil
    }
}

struct TextbookSupplementEditorView: View {
    let grade: TextbookDataProvider.Grade
    let semester: TextbookDataProvider.Semester
    let lesson: TextbookDataProvider.TextbookLesson
    let existingCharacter: TextbookDataProvider.TextbookCharacter?
    let existingSupplement: TextbookSupplement?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var charInput: String
    @State private var wordsInput: String

    init(
        grade: TextbookDataProvider.Grade,
        semester: TextbookDataProvider.Semester,
        lesson: TextbookDataProvider.TextbookLesson,
        existingCharacter: TextbookDataProvider.TextbookCharacter?,
        existingSupplement: TextbookSupplement?
    ) {
        self.grade = grade
        self.semester = semester
        self.lesson = lesson
        self.existingCharacter = existingCharacter
        self.existingSupplement = existingSupplement
        _charInput = State(initialValue: existingCharacter?.char ?? "")
        _wordsInput = State(initialValue: existingSupplement?.words.joined(separator: "、")
            ?? existingCharacter?.words.joined(separator: "、")
            ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("课文") {
                    Text("\(TextbookDataProvider.semesterDisplayName(grade: grade, semester: semester)) · \(lesson.displayLabel)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("字词") {
                    TextField("字", text: $charInput)
                        .textInputAutocapitalization(.never)
                    TextField("词语，用、或，分隔", text: $wordsInput, axis: .vertical)
                        .lineLimit(3...6)
                }

                if existingSupplement != nil {
                    Section {
                        Button("删除手动补充", role: .destructive) {
                            deleteSupplement()
                        }
                    }
                }
            }
            .navigationTitle(existingCharacter == nil ? "补充字词" : "编辑字词")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") {
                        saveSupplement()
                    }
                    .disabled(parsedChar == nil || parsedWords.isEmpty)
                }
            }
        }
    }

    private var parsedChar: String? {
        let trimmed = charInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(1))
    }

    private var parsedWords: [String] {
        wordsInput
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "、", with: ",")
            .split(whereSeparator: { $0 == "," || $0.isWhitespace || $0.isNewline })
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func saveSupplement() {
        guard let parsedChar else { return }
        try? TextbookDataProvider.saveSupplement(
            grade: grade,
            semester: semester,
            lesson: lesson,
            char: parsedChar,
            words: parsedWords,
            modelContext: modelContext
        )
        dismiss()
    }

    private func deleteSupplement() {
        guard let existingSupplement else { return }
        try? TextbookDataProvider.deleteSupplement(existingSupplement, modelContext: modelContext)
        dismiss()
    }
}
