import XCTest
@testable import AnkiAnna

/// Tests for subtask 2: Expand TextbookDataProvider to support grades 1-5
final class TextbookGradeTests: XCTestCase {

    // MARK: - Grade enum

    func testGradeEnumAllCases() {
        let grades = TextbookDataProvider.Grade.allCases
        XCTAssertEqual(grades.count, 5)
        XCTAssertEqual(grades.first?.rawValue, 1)
        XCTAssertEqual(grades.last?.rawValue, 5)
    }

    func testGradeDisplayName() {
        XCTAssertEqual(TextbookDataProvider.Grade.grade1.displayName, "一年级")
        XCTAssertEqual(TextbookDataProvider.Grade.grade2.displayName, "二年级")
        XCTAssertEqual(TextbookDataProvider.Grade.grade3.displayName, "三年级")
        XCTAssertEqual(TextbookDataProvider.Grade.grade4.displayName, "四年级")
        XCTAssertEqual(TextbookDataProvider.Grade.grade5.displayName, "五年级")
    }

    // MARK: - Resource naming

    func testResourceName() {
        XCTAssertEqual(
            TextbookDataProvider.resourceName(grade: .grade1, semester: .upper),
            "textbook_grade1_upper"
        )
        XCTAssertEqual(
            TextbookDataProvider.resourceName(grade: .grade3, semester: .lower),
            "textbook_grade3_lower"
        )
    }

    // MARK: - Loading with grade parameter

    func testLoadLessonsWithGrade() {
        // Grade 2 upper should still work (existing data)
        let lessons = TextbookDataProvider.loadLessons(grade: .grade2, semester: .upper)
        XCTAssertFalse(lessons.isEmpty)
        XCTAssertEqual(lessons.first?.unit, 1)
    }

    func testLoadLessonsGrade2LowerStillWorks() {
        let lessons = TextbookDataProvider.loadLessons(grade: .grade2, semester: .lower)
        XCTAssertFalse(lessons.isEmpty)
    }

    // MARK: - Semester display name with grade

    func testSemesterDisplayNameWithGrade() {
        XCTAssertEqual(
            TextbookDataProvider.semesterDisplayName(grade: .grade1, semester: .upper),
            "一年级上册"
        )
        XCTAssertEqual(
            TextbookDataProvider.semesterDisplayName(grade: .grade3, semester: .lower),
            "三年级下册"
        )
    }

    // MARK: - All characters across grades

    func testAllCharactersIncludesMultipleGrades() {
        let chars = TextbookDataProvider.allCharacters()
        // Should have characters from grade 2 at minimum
        XCTAssertFalse(chars.isEmpty)
    }

    // MARK: - Context for words with grade

    func testContextForWordsWithGrade() {
        let context = TextbookDataProvider.contextForWords(["两"], grade: .grade2, semester: .upper)
        XCTAssertFalse(context.isEmpty)
        XCTAssertTrue(context.contains("两"))
    }

    func testGrade3LowerLesson6ContainsMissingCharacters() {
        let lessons = TextbookDataProvider.loadLessons(grade: .grade3, semester: .lower)
        let lesson6 = try? XCTUnwrap(lessons.first { $0.lesson == 6 })
        XCTAssertEqual(lesson6?.title, "陶罐和铁罐")

        let chars = Set(lesson6?.characters.map(\.char) ?? [])
        ["陶", "罐", "恼", "逝", "讶", "提", "怒", "瞧", "翻"].forEach { char in
            XCTAssertTrue(chars.contains(char), "Missing \(char) in grade 3 lower lesson 6")
        }
    }

    func testGrade3LowerLessonsFrom6To28Exist() {
        let lessons = TextbookDataProvider.loadLessons(grade: .grade3, semester: .lower)
        let lessonNumbers = Set(lessons.map(\.lesson))
        let expected = Set(6...28)

        expected.forEach { lesson in
            XCTAssertTrue(lessonNumbers.contains(lesson), "Missing grade 3 lower lesson \(lesson)")
        }
    }

    func testGrade3LowerLesson7ContainsCombinedCharacterSet() throws {
        let lessons = TextbookDataProvider.loadLessons(grade: .grade3, semester: .lower)
        let lesson7 = try XCTUnwrap(lessons.first { $0.lesson == 7 })

        XCTAssertEqual(lesson7.title, "鹿角和鹿腿")

        let chars = Set(lesson7.characters.map(\.char))
        [
            "鹿", "塘", "映", "欣", "赏", "匀", "称", "禁", "皱", "配",
            "怨", "狮", "逼", "撒", "提", "瞧", "翻", "致", "哎", "豫", "丧", "追", "叹", "逃"
        ].forEach { char in
            XCTAssertTrue(chars.contains(char), "Missing \(char) in grade 3 lower lesson 7")
        }
    }

    func testGrade3LowerMergedSourcesIncludeAdditionalCharacters() throws {
        let lessons = TextbookDataProvider.loadLessons(grade: .grade3, semester: .lower)

        let lesson9 = try XCTUnwrap(lessons.first { $0.lesson == 9 })
        XCTAssertTrue(Set(lesson9.characters.map(\.char)).isSuperset(of: ["爆", "逢"]))

        let lesson20 = try XCTUnwrap(lessons.first { $0.lesson == 20 })
        XCTAssertTrue(Set(lesson20.characters.map(\.char)).contains("希"))
    }

    func testMergeLessonsAddsManualCharacterAndWords() throws {
        let baseLessons = [
            TextbookDataProvider.TextbookLesson(
                lesson: 6,
                title: "陶罐和铁罐",
                type: "课文",
                unit: 2,
                characters: [
                    TextbookDataProvider.TextbookCharacter(char: "陶", words: ["陶罐"]),
                    TextbookDataProvider.TextbookCharacter(char: "罐", words: ["水罐"])
                ]
            )
        ]

        let supplements = [
            TextbookSupplement(
                grade: 3,
                semester: "lower",
                lesson: 6,
                lessonTitle: "陶罐和铁罐",
                unit: 2,
                char: "陶",
                words: ["陶器", "陶土"]
            ),
            TextbookSupplement(
                grade: 3,
                semester: "lower",
                lesson: 6,
                lessonTitle: "陶罐和铁罐",
                unit: 2,
                char: "怒",
                words: ["发怒", "怒气"]
            )
        ]

        let merged = TextbookDataProvider.mergeLessons(baseLessons: baseLessons, supplements: supplements)
        let lesson6 = try XCTUnwrap(merged.first)

        XCTAssertEqual(lesson6.characters.first { $0.char == "陶" }?.words, ["陶罐", "陶器", "陶土"])
        XCTAssertEqual(lesson6.characters.first { $0.char == "怒" }?.words, ["发怒", "怒气"])
    }
}
