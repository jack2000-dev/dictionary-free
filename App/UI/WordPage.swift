/// The content of a word page, grouped for display.
struct WordPage: Sendable {
    struct Definition: Sendable {
        let text: String
        let examples: [String]
    }

    struct Part: Identifiable, Sendable {
        let name: String
        var simple: [Definition] = []
        var full: [Definition] = []
        var extraExamples: [String] = []

        var id: String { name }
    }

    struct RelatedWord: Identifiable, Sendable {
        let text: String
        /// Set only if the word has its own page.
        let hit: WordHit?

        var id: String { text }
    }

    let pronunciations: [Entry.Pronunciation]
    let drawing: String?
    let parts: [Part]
    let synonyms: [RelatedWord]
    let antonyms: [RelatedWord]
    let related: [RelatedWord]
    let origins: [String]

    static func load(_ hit: WordHit, from store: DictionaryStore) async throws -> WordPage {
        let entry = try await store.entry(id: hit.id)
        let senses = (entry.full ?? []).flatMap { $0.senses ?? [] }
        return WordPage(
            pronunciations: entry.pronunciations ?? [],
            drawing: entry.drawing,
            parts: parts(of: entry),
            synonyms: try await resolve(senses.flatMap { $0.synonyms ?? [] }, on: hit, in: store),
            antonyms: try await resolve(senses.flatMap { $0.antonyms ?? [] }, on: hit, in: store),
            related: try await resolve(senses.flatMap { $0.related ?? [] }, on: hit, in: store),
            origins: entry.origins ?? []
        )
    }

    private static func parts(of entry: Entry) -> [Part] {
        var parts: [Part] = []
        func index(of name: String?) -> Int {
            let name = name ?? ""
            if let index = parts.firstIndex(where: { $0.name == name }) { return index }
            parts.append(Part(name: name))
            return parts.count - 1
        }
        for group in entry.simple ?? [] {
            parts[index(of: group.partOfSpeech)].simple += (group.definitions ?? []).compactMap {
                definition($0.text, $0.examples)
            }
        }
        for group in entry.full ?? [] {
            let index = index(of: group.partOfSpeech)
            parts[index].full += (group.senses ?? []).compactMap { definition($0.text, $0.examples) }
            parts[index].extraExamples += group.extraExamples ?? []
        }
        return parts
    }

    private static func definition(_ text: String?, _ examples: [String]?) -> Definition? {
        text.map { Definition(text: $0, examples: examples ?? []) }
    }

    private static func resolve(
        _ words: [String], on page: WordHit, in store: DictionaryStore
    ) async throws -> [RelatedWord] {
        var seen: Set<String> = [page.display]
        var result: [RelatedWord] = []
        for word in words where seen.insert(word).inserted {
            let hit = try await store.lookup(word)
            result.append(RelatedWord(text: word, hit: hit?.id == page.id ? nil : hit))
        }
        return result
    }
}
