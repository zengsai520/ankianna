import Foundation
import SwiftData

enum CardType: String, Codable {
    case chineseWriting
    case englishSpelling
}

enum CardSource: String, Codable {
    case manual
    case aiGenerated
    case textbook
}

@Model
final class Card {
    var id: UUID
    var type: CardType
    var answer: String
    @Relationship(deleteRule: .cascade) var contexts: [CardContext]
    var audioText: String
    var hint: String?
    var tags: [String]
    var source: CardSource
    var createdAt: Date

    var canDeleteContext: Bool {
        contexts.count > 1
    }

    init(
        type: CardType,
        answer: String,
        audioText: String,
        hint: String? = nil,
        tags: [String] = [],
        source: CardSource = .manual
    ) {
        self.id = UUID()
        self.type = type
        self.answer = answer
        self.contexts = []
        self.audioText = audioText
        self.hint = hint
        self.tags = tags
        self.source = source
        self.createdAt = Date()
    }
}

@Model
final class TextbookSupplement {
    var id: UUID
    var grade: Int
    var semester: String
    var lesson: Int
    var lessonTitle: String
    var unit: Int
    var char: String
    var words: [String]
    var createdAt: Date

    init(
        grade: Int,
        semester: String,
        lesson: Int,
        lessonTitle: String,
        unit: Int,
        char: String,
        words: [String]
    ) {
        self.id = UUID()
        self.grade = grade
        self.semester = semester
        self.lesson = lesson
        self.lessonTitle = lessonTitle
        self.unit = unit
        self.char = char
        self.words = words
        self.createdAt = Date()
    }
}
