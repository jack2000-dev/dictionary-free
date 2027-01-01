import Foundation

/// One row in the search results.
struct WordHit: Identifiable, Hashable, Sendable {
    let id: Int
    let display: String
    let flags: Int
    /// The form the user typed, such as "ran" for the word "run".
    let formOf: String?

    var isOffensive: Bool { flags & 1 != 0 }
    var allowsPhoto: Bool { flags & 2 != 0 }
}

/// The content of one word page. Field names follow `data/SCHEMA.md`.
struct Entry: Decodable, Sendable {
    struct Pronunciation: Decodable, Sendable {
        let label: String?
        let text: String?
        enum CodingKeys: String, CodingKey { case label = "l", text = "t" }
    }

    struct SimpleGroup: Decodable, Sendable {
        let partOfSpeech: String?
        let definitions: [SimpleDefinition]?
        enum CodingKeys: String, CodingKey { case partOfSpeech = "p", definitions = "d" }
    }

    struct SimpleDefinition: Decodable, Sendable {
        let text: String?
        let examples: [String]?
        enum CodingKeys: String, CodingKey { case text = "t", examples = "e" }
    }

    struct FullGroup: Decodable, Sendable {
        let partOfSpeech: String?
        let senses: [Sense]?
        let extraExamples: [String]?
        enum CodingKeys: String, CodingKey { case partOfSpeech = "p", senses = "s", extraExamples = "x" }
    }

    struct Sense: Decodable, Sendable {
        let text: String?
        let examples: [String]?
        let synonyms: [String]?
        let antonyms: [String]?
        let related: [String]?
        enum CodingKeys: String, CodingKey {
            case text = "t", examples = "e", synonyms = "s", antonyms = "a", related = "r"
        }
    }

    let pronunciations: [Pronunciation]?
    let simple: [SimpleGroup]?
    let full: [FullGroup]?
    let origins: [String]?
    let drawing: String?

    enum CodingKeys: String, CodingKey {
        case pronunciations = "i", simple = "m", full = "p", origins = "o", drawing = "v"
    }
}

/// A Wikipedia photo with the credit its licence requires.
struct WikiPhoto: Equatable, Sendable {
    let imageURL: URL
    /// The Wikipedia article.
    let pageURL: URL
    /// The photo's own page, which has its full credit.
    let sourceURL: URL
    let author: String?
    let license: String
    let licenseURL: URL?
}

enum PhotoResult: Equatable, Sendable {
    case photo(WikiPhoto)
    /// No usable photo: no page, a disambiguation page, no image, or no licence.
    case none
    /// The network failed.
    case failed
}
