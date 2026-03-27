import Foundation
import SwiftData

/// Loads textbook vocabulary data from bundled JSON resources
/// to provide context for AI card generation.
enum TextbookDataProvider {

    struct TextbookLesson: Decodable {
        let lesson: Int
        let title: String
        let type: String
        let unit: Int
        let characters: [TextbookCharacter]

        var displayLabel: String {
            type == "识字" ? "识字\(lesson) \(title)" : "第\(lesson)课 \(title)"
        }
    }

    struct TextbookCharacter: Decodable {
        let char: String
        let words: [String]
    }

    // MARK: - Grade enum

    enum Grade: Int, CaseIterable, Codable {
        case grade1 = 1, grade2, grade3, grade4, grade5

        var displayName: String {
            switch self {
            case .grade1: return "一年级"
            case .grade2: return "二年级"
            case .grade3: return "三年级"
            case .grade4: return "四年级"
            case .grade5: return "五年级"
            }
        }
    }

    // MARK: - Semester enum

    enum Semester: String, CaseIterable, Codable {
        case upper
        case lower

        var displayName: String {
            switch self {
            case .upper: return "上册"
            case .lower: return "下册"
            }
        }
    }

    // MARK: - Resource naming

    /// Build the JSON resource name for a given grade and semester
    static func resourceName(grade: Grade, semester: Semester) -> String {
        "textbook_grade\(grade.rawValue)_\(semester.rawValue)"
    }

    /// Human-readable display name combining grade and semester
    static func semesterDisplayName(grade: Grade, semester: Semester) -> String {
        let semesterSuffix = semester == .upper ? "上册" : "下册"
        return "\(grade.displayName)\(semesterSuffix)"
    }

    // MARK: - Loading

    /// Load all lessons for a specific grade and semester
    static func loadLessons(grade: Grade, semester: Semester) -> [TextbookLesson] {
        let name = resourceName(grade: grade, semester: semester)
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let lessons = try? JSONDecoder().decode([TextbookLesson].self, from: data) else {
            return []
        }
        return lessons
    }

    /// Load lessons merged with local manual supplements stored on this device.
    static func loadLessons(grade: Grade, semester: Semester, modelContext: ModelContext) -> [TextbookLesson] {
        let baseLessons = loadLessons(grade: grade, semester: semester)
        let supplements = supplementsForLessons(grade: grade, semester: semester, modelContext: modelContext)
        return mergeLessons(baseLessons: baseLessons, supplements: supplements)
    }

    /// Backward-compatible: load lessons for grade 2 (existing callers)
    static func loadLessons(semester: Semester) -> [TextbookLesson] {
        loadLessons(grade: .grade2, semester: semester)
    }

    static func mergeLessons(
        baseLessons: [TextbookLesson],
        supplements: [TextbookSupplement]
    ) -> [TextbookLesson] {
        var mergedByLesson = Dictionary(uniqueKeysWithValues: baseLessons.map { ($0.lesson, $0) })

        let groupedSupplements = Dictionary(grouping: supplements, by: \.lesson)
        for (lessonNumber, lessonSupplements) in groupedSupplements {
            let sortedSupplements = lessonSupplements.sorted {
                if $0.createdAt == $1.createdAt {
                    return $0.char < $1.char
                }
                return $0.createdAt < $1.createdAt
            }

            if var lesson = mergedByLesson[lessonNumber] {
                var characters = lesson.characters
                for supplement in sortedSupplements {
                    if let index = characters.firstIndex(where: { $0.char == supplement.char }) {
                        let mergedWords = mergeWords(base: characters[index].words, extra: supplement.words)
                        characters[index] = TextbookCharacter(char: supplement.char, words: mergedWords)
                    } else {
                        characters.append(TextbookCharacter(char: supplement.char, words: supplement.words))
                    }
                }
                lesson = TextbookLesson(
                    lesson: lesson.lesson,
                    title: lesson.title,
                    type: lesson.type,
                    unit: lesson.unit,
                    characters: characters
                )
                mergedByLesson[lessonNumber] = lesson
            } else if let first = sortedSupplements.first {
                let characters = sortedSupplements.map {
                    TextbookCharacter(char: $0.char, words: $0.words)
                }
                mergedByLesson[lessonNumber] = TextbookLesson(
                    lesson: lessonNumber,
                    title: first.lessonTitle,
                    type: "课文",
                    unit: first.unit,
                    characters: characters
                )
            }
        }

        return mergedByLesson.values.sorted { $0.lesson < $1.lesson }
    }

    @MainActor
    static func saveSupplement(
        grade: Grade,
        semester: Semester,
        lesson: TextbookLesson,
        char: String,
        words: [String],
        modelContext: ModelContext
    ) throws {
        let normalizedChar = char.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedWords = normalizeWords(words)

        guard !normalizedChar.isEmpty, !normalizedWords.isEmpty else { return }

        if let existing = existingSupplement(
            grade: grade,
            semester: semester,
            lesson: lesson.lesson,
            char: normalizedChar,
            modelContext: modelContext
        ) {
            existing.words = normalizedWords
        } else {
            let supplement = TextbookSupplement(
                grade: grade.rawValue,
                semester: semester.rawValue,
                lesson: lesson.lesson,
                lessonTitle: lesson.title,
                unit: lesson.unit,
                char: normalizedChar,
                words: normalizedWords
            )
            modelContext.insert(supplement)
        }

        try modelContext.save()
    }

    @MainActor
    static func deleteSupplement(_ supplement: TextbookSupplement, modelContext: ModelContext) throws {
        modelContext.delete(supplement)
        try modelContext.save()
    }

    // MARK: - Context

    /// Find textbook words and their phrases for given target characters.
    /// Returns a context string suitable for injection into AI prompts.
    static func contextForWords(_ words: [String], grade: Grade, semester: Semester) -> String {
        let lessons = loadLessons(grade: grade, semester: semester)
        var matches: [(char: String, lesson: String, words: [String])] = []
        let displayName = semesterDisplayName(grade: grade, semester: semester)

        for lesson in lessons {
            for char in lesson.characters {
                if words.contains(char.char) {
                    matches.append((
                        char: char.char,
                        lesson: "\(displayName) \(lesson.title)",
                        words: char.words
                    ))
                }
            }
        }

        guard !matches.isEmpty else { return "" }

        var lines: [String] = ["以下是课本中这些字的组词参考："]
        for match in matches {
            lines.append("- \(match.char)（\(match.lesson)）：\(match.words.joined(separator: "、"))")
        }
        return lines.joined(separator: "\n")
    }

    /// Backward-compatible: search across all grades and semesters
    static func contextForWords(_ words: [String], semester: Semester? = nil) -> String {
        var allMatches: [(char: String, lesson: String, words: [String])] = []

        let grades = Grade.allCases
        let semesters: [Semester] = semester.map { [$0] } ?? Semester.allCases

        for grade in grades {
            for sem in semesters {
                let lessons = loadLessons(grade: grade, semester: sem)
                let displayName = semesterDisplayName(grade: grade, semester: sem)
                for lesson in lessons {
                    for char in lesson.characters {
                        if words.contains(char.char) {
                            allMatches.append((
                                char: char.char,
                                lesson: "\(displayName) \(lesson.title)",
                                words: char.words
                            ))
                        }
                    }
                }
            }
        }

        guard !allMatches.isEmpty else { return "" }

        var lines: [String] = ["以下是课本中这些字的组词参考："]
        for match in allMatches {
            lines.append("- \(match.char)（\(match.lesson)）：\(match.words.joined(separator: "、"))")
        }
        return lines.joined(separator: "\n")
    }

    /// Get all characters from a specific unit for browsing
    static func charactersForUnit(semester: Semester, unit: Int) -> [TextbookCharacter] {
        loadLessons(semester: semester)
            .filter { $0.unit == unit }
            .flatMap { $0.characters }
    }

    /// Convert textbook words into phrase contexts (deterministic, no AI)
    static func phrasesFromTextbookWords(char: String, words: [String])
        -> [(type: ContextType, text: String, fullText: String)] {
        words.map { word in
            (type: .phrase,
             text: word.replacingOccurrences(of: char, with: "___"),
             fullText: word)
        }
    }

    /// Get all unique characters across all grades and semesters
    static func allCharacters() -> [String] {
        var chars: [String] = []
        for grade in Grade.allCases {
            for sem in Semester.allCases {
                for lesson in loadLessons(grade: grade, semester: sem) {
                    for char in lesson.characters {
                        if !chars.contains(char.char) {
                            chars.append(char.char)
                        }
                    }
                }
            }
        }
        return chars
    }

    private static func mergeWords(base: [String], extra: [String]) -> [String] {
        var merged: [String] = []
        for word in base + extra {
            let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, !merged.contains(trimmed) {
                merged.append(trimmed)
            }
        }
        return merged
    }

    private static func normalizeWords(_ words: [String]) -> [String] {
        var normalized: [String] = []
        for word in words {
            let trimmed = word.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, !normalized.contains(trimmed) {
                normalized.append(trimmed)
            }
        }
        return normalized
    }

    private static func supplementsForLessons(
        grade: Grade,
        semester: Semester,
        modelContext: ModelContext
    ) -> [TextbookSupplement] {
        let descriptor = FetchDescriptor<TextbookSupplement>(sortBy: [SortDescriptor(\.createdAt)])
        let allSupplements = (try? modelContext.fetch(descriptor)) ?? []
        return allSupplements.filter {
            $0.grade == grade.rawValue && $0.semester == semester.rawValue
        }
    }

    @MainActor
    static func existingSupplement(
        grade: Grade,
        semester: Semester,
        lesson: Int,
        char: String,
        modelContext: ModelContext
    ) -> TextbookSupplement? {
        let descriptor = FetchDescriptor<TextbookSupplement>(sortBy: [SortDescriptor(\.createdAt)])
        let allSupplements = (try? modelContext.fetch(descriptor)) ?? []
        return allSupplements.first {
            $0.grade == grade.rawValue &&
            $0.semester == semester.rawValue &&
            $0.lesson == lesson &&
            $0.char == char
        }
    }
}
