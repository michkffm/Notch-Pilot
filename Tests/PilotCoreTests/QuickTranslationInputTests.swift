import Foundation
import XCTest
@testable import PilotCore

final class QuickTranslationInputTests: XCTestCase {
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
