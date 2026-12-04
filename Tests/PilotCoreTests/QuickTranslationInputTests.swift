import Foundation
import XCTest
@testable import PilotCore

final class QuickTranslationInputTests: XCTestCase {
    func testDirectionStoresOnlyLanguageCodesAndRejectsInvalidPreferences() {
        for source in QuickTranslationLanguage.allCases {
            for target in QuickTranslationLanguage.allCases where source != target {
                let direction = QuickTranslationDirection(rawValue: "\(source.rawValue):\(target.rawValue)")
                XCTAssertEqual(direction?.source, source)
                XCTAssertEqual(direction?.target, target)
                XCTAssertEqual(direction?.rawValue, "\(source.rawValue):\(target.rawValue)")
            }
        }
        XCTAssertEqual(QuickTranslationDirection.initial.rawValue, "de:en")
        for invalid in ["de:de", "de:it", "de:en:fr", "de", ":en", " de:en"] {
            XCTAssertNil(QuickTranslationDirection(rawValue: invalid))
        }
    }

    func testDirectionSwapsRatherThanSelectingSameLanguage() {
        let direction = QuickTranslationDirection.initial
        XCTAssertEqual(direction.selectingSource(.english), direction.reversed)
        XCTAssertEqual(direction.selectingTarget(.german), direction.reversed)
        XCTAssertEqual(direction.reversed.reversed, direction)
        XCTAssertEqual(direction.selectingSource(.french).rawValue, "fr:en")
        XCTAssertEqual(direction.selectingTarget(.spanish).rawValue, "de:es")
        XCTAssertEqual(direction.selectingTarget(.english), direction)
    }

    func testRequestKeepsParagraphsAndChosenLanguages() throws {
        let request = try QuickTranslationRequest(text: "  Guten Morgen.\n\nBis bald.  ", source: .german, target: .spanish)
        XCTAssertEqual(request.text, "Guten Morgen.\n\nBis bald.")
        XCTAssertEqual(request.source, .german)
        XCTAssertEqual(request.target, .spanish)
    }

    func testEmptyAndSameLanguageAreRejected() {
        assertError(.empty, text: " \n \t")
        assertError(.sameLanguage, text: "Bonjour", source: .french, target: .french)
    }

    func testCharacterAndByteLimitsAreIndependent() throws {
        let length = QuickTranslationRequest.maximumCharacters
        let maximum = String(repeating: "é", count: length)
        XCTAssertEqual(try QuickTranslationRequest(text: maximum, source: .french, target: .english).text.count, length)
        assertError(.tooLong, text: maximum + "e")
        let enormousGrapheme = "a" + String(repeating: "\u{0301}", count: QuickTranslationRequest.maximumUTF8Bytes)
        XCTAssertEqual(enormousGrapheme.count, 1)
        assertError(.tooLong, text: enormousGrapheme)
    }

    func testCompletionMustStillMatchCurrentTextAndLanguageDirection() throws {
        let direction = QuickTranslationDirection.initial
        let request = try QuickTranslationRequest(text: " Guten Morgen ", source: direction.source, target: direction.target)
        XCTAssertTrue(request.matches(text: "\nGuten Morgen ", direction: direction))
        XCTAssertFalse(request.matches(text: "Guten Morgen", direction: direction.selectingTarget(.french)))
        XCTAssertFalse(request.matches(text: "Guten Morgen", direction: direction.selectingSource(.spanish)))
        XCTAssertFalse(request.matches(text: "Guten Morgen", direction: direction.reversed))
        XCTAssertFalse(request.matches(text: "Gute Nacht", direction: direction))
        let oversized = String(repeating: " ", count: QuickTranslationRequest.maximumUTF8Bytes) + request.text
        XCTAssertFalse(request.matches(text: oversized, direction: direction))
    }

    func testRepeatedRequestUsesDistinctJobIdentity() throws {
        let first = try QuickTranslationRequest(text: "Bonjour", source: .french, target: .german)
        let second = try QuickTranslationRequest(text: first.text, source: first.source, target: first.target)
        XCTAssertNotEqual(first.id, second.id)
    }

    private func assertError(
        _ expected: QuickTranslationInputError, text: String,
        source: QuickTranslationLanguage = .german, target: QuickTranslationLanguage = .english
    ) {
        XCTAssertThrowsError(try QuickTranslationRequest(text: text, source: source, target: target)) {
            XCTAssertEqual($0 as? QuickTranslationInputError, expected)
        }
    }
}
