import Foundation

public enum QuickTranslationLanguage: String, CaseIterable, Sendable {
    case german = "de"
    case english = "en"
    case french = "fr"
    case spanish = "es"
}

/// One preference value keeps the two language choices distinct across windows
/// and app launches. It contains only language codes, never translation text.
public struct QuickTranslationDirection: RawRepresentable, Equatable, Sendable {
    public static let initial = Self(source: .german, target: .english)
    public let source: QuickTranslationLanguage
    public let target: QuickTranslationLanguage

    private init(source: QuickTranslationLanguage, target: QuickTranslationLanguage) {
        self.source = source
        self.target = target
    }

    public init?(rawValue: String) {
        let codes = rawValue.split(separator: ":", omittingEmptySubsequences: false)
        guard codes.count == 2,
              let source = QuickTranslationLanguage(rawValue: String(codes[0])),
              let target = QuickTranslationLanguage(rawValue: String(codes[1])),
              source != target else { return nil }
        self.init(source: source, target: target)
    }

    public var rawValue: String { "\(source.rawValue):\(target.rawValue)" }
    public var reversed: Self { Self(source: target, target: source) }

    public func selectingSource(_ language: QuickTranslationLanguage) -> Self {
        language == target ? reversed : Self(source: language, target: target)
    }

    public func selectingTarget(_ language: QuickTranslationLanguage) -> Self {
        language == source ? reversed : Self(source: source, target: language)
    }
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

    public func matches(text currentText: String, direction: QuickTranslationDirection) -> Bool {
        source == direction.source && target == direction.target
            && currentText.utf8.count <= Self.maximumUTF8Bytes
            && text == currentText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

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
