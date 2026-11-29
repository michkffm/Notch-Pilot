import Foundation

public enum QuickTranslationLanguage: String, CaseIterable, Sendable {
    case german = "de"
    case english = "en"
    case french = "fr"
    case spanish = "es"
}

public enum QuickTranslationInputError: Error, Equatable, Sendable {
    case empty
    case tooLong
    case sameLanguage
}

/// A single explicit request. No text is persisted by the app.
public struct QuickTranslationRequest: Equatable, Identifiable, Sendable {
    public static let maximumCharacters = 6_000
    public static let maximumUTF8Bytes = 64_000
    public let id: UUID
    public let source: QuickTranslationLanguage
    public let target: QuickTranslationLanguage
    public let text: String

    public init(
        text: String, source: QuickTranslationLanguage, target: QuickTranslationLanguage, id: UUID = UUID()
    ) throws {
        guard source != target else { throw QuickTranslationInputError.sameLanguage }
        guard text.utf8.count <= Self.maximumUTF8Bytes else { throw QuickTranslationInputError.tooLong }
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw QuickTranslationInputError.empty }
        guard cleaned.count <= Self.maximumCharacters else { throw QuickTranslationInputError.tooLong }
        self.id = id
        self.source = source
        self.target = target
        self.text = cleaned
    }
}
