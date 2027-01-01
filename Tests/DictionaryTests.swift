import Foundation
import Testing
import UIKit
@testable import DictionaryFree

private let databaseURL = Bundle.main.url(forResource: "dictionary", withExtension: "sqlite")!
private let wordCount = (try? Database(url: databaseURL).meta("word_count")).flatMap { $0 }.flatMap { Int($0) } ?? 0
/// Until the full dictionary is published, tests run on a fixture of a few hundred words.
private let hasFullDictionary = wordCount >= 125_000

/// Serialized so that other tests do not disturb the timings.
@Suite(.serialized) struct DictionaryTests {
    private let store: DictionaryStore

    init() throws {
        store = try DictionaryStore(url: databaseURL)
    }

    private func entry(_ word: String) async throws -> Entry {
        let hit = try #require(try await store.lookup(word))
        #expect(hit.display == word)
        return try await store.entry(id: hit.id)
    }

    @Test func prefixShowsCommonWordsFirst() async throws {
        let firstFive = try await store.search("bri").prefix(5).map(\.display)
        for word in ["bring", "bright", "bridge"] {
            #expect(firstFive.contains(word), "\(word) is not in \(firstFive)")
        }
    }

    @Test func formFindsItsWord() async throws {
        let hit = try #require(try await store.search(" ran ").first { $0.display == "run" })
        #expect(hit.formOf == "ran")
    }

    @Test func accentsAndCaseAreIgnored() async throws {
        let accented = try await store.search("Café").map(\.id)
        let plain = try await store.search("cafe").map(\.id)
        #expect(!plain.isEmpty)
        #expect(Set(accented) == Set(plain))

        let polish = try await store.search("polish").map(\.display)
        #expect(polish.first == "polish")
        #expect(polish.contains("Polish"))
        #expect(try await store.search("Polish").first?.display == "Polish")
    }

    @Test func lookupPrefersTheExactSpelling() async throws {
        #expect(try await store.lookup("Polish")?.display == "Polish")
        #expect(try await store.lookup("polish")?.display == "polish")
        #expect(try await store.lookup("BRIDGE")?.display == "bridge")
        #expect(try await store.lookup("zzzzqqq") == nil)
        #expect(try await store.lookup("") == nil)
    }

    @Test(arguments: ["fuck", "bitch"])
    func offensiveWordAppearsOnlyWhenTypedInFull(_ word: String) async throws {
        let exact = try await store.search(word)
        #expect(exact.first?.display == word)
        #expect(exact.first?.isOffensive == true)
        for length in 1..<word.count {
            let hits = try await store.search(String(word.prefix(length)))
            #expect(!hits.contains { $0.display == word })
        }
    }

    @Test(arguments: ["come", "came", "bitches", "fucks"])
    func formNeverLeadsToAnOffensiveWord(_ form: String) async throws {
        #expect(!(try await store.search(form)).contains { $0.isOffensive })
    }

    @Test(arguments: ["the", "because", "with", "she", "should", "isn't"])
    func grammarWordsExist(_ word: String) async throws {
        #expect(try await store.search(word).first?.display == word)
        #expect(try await entry(word).simple?.isEmpty == false)
    }

    @Test func entriesHaveTheirContent() async throws {
        let lucid = try await entry("lucid")
        #expect(lucid.pronunciations?.first?.text != nil)
        #expect(lucid.simple?.first?.definitions?.first?.text != nil)
        #expect(lucid.origins?.isEmpty == false)
        let senses = lucid.full?.flatMap { $0.senses ?? [] } ?? []
        #expect(senses.contains { $0.synonyms?.isEmpty == false })

        let drawing = try #require(try await entry("bridge").drawing)
        #expect(UIImage(named: drawing) != nil)

        let serendipity = try #require(try await store.lookup("serendipity"))
        #expect(!serendipity.allowsPhoto)
    }

    @Test func everyEntryDecodes() async throws {
        #expect(wordCount > 0)
        for id in 0..<wordCount {
            let entry = try await store.entry(id: id)
            // Grammar words such as "the" have only simple meanings.
            #expect((entry.full ?? []).isEmpty == false || (entry.simple ?? []).isEmpty == false,
                    "Entry \(id) has no meaning")
        }
        for id in [-1, wordCount, wordCount + 64] {
            await #expect(throws: DictionaryError.self) { try await store.entry(id: id) }
        }
    }

    @Test(arguments: [
        "'; DROP TABLE word;--", "🌉", "👩‍👩‍👧‍👦❤️", "\0", "a\0b", "%", "\u{301}", "\u{10FFFF}",
        String(repeating: "a", count: 10_000), String(repeating: "é ", count: 5_000),
    ])
    func unusualInputIsHarmless(_ text: String) async throws {
        #expect(try await store.search(text).count <= 30)
        _ = try await store.lookup(text)
        _ = try await SpellSuggester(url: databaseURL).suggest(text)
    }

    @Test(arguments: ["", "  \n"])
    func emptyInputHasNoResults(_ text: String) async throws {
        #expect(try await store.search(text).isEmpty)
    }

    @Test func resultsAreLimitedAndUnique() async throws {
        for letter in "abcdefghijklmnopqrstuvwxyz" {
            let ids = try await store.search(String(letter)).map(\.id)
            #expect(ids.count <= 30)
            #expect(Set(ids).count == ids.count)
        }
    }

    @Test func damagedOrMissingFileThrows() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let missing = folder.appending(path: "missing.sqlite")
        #expect(throws: DictionaryError.self) { try DictionaryStore(url: missing) }

        let damaged = folder.appending(path: "damaged.sqlite")
        try Data(repeating: 7, count: 8192).write(to: damaged)
        #expect(throws: DictionaryError.self) { try DictionaryStore(url: damaged) }
    }

    @Test(.enabled(if: hasFullDictionary), arguments: [("recieve", "receive"), ("definately", "definitely")])
    func misspellingSuggestsTheWord(_ typed: String, _ expected: String) async throws {
        let hits = try await SpellSuggester(url: databaseURL).suggest(typed)
        #expect(hits.first?.display == expected)
        #expect(hits.count <= 4)
    }

    @Test func suggestionsNeedThreeLetters() async throws {
        #expect(try await SpellSuggester(url: databaseURL).suggest("rn").isEmpty)
    }

    @Test(.enabled(if: hasFullDictionary))
    func searchAndEntriesAreFast() async throws {
        let clock = ContinuousClock()
        var searches: [Duration] = []
        var loads: [Duration] = []
        for step in 0..<1000 {
            // A large odd step spreads the samples and defeats the block cache.
            let id = step * 7919 % wordCount
            let start = clock.now
            _ = try await store.entry(id: id)
            loads.append(clock.now - start)
        }
        let letters = Array("abcdefghijklmnopqrstuvwxyz")
        for step in 0..<1000 {
            // "a" to "z", then "aa", "ba" and so on, up to three letters.
            let text = String([letters[step % 26]]) + (step < 26 ? "" : String(letters[step / 26 % 26]))
                + (step < 676 ? "" : "e")
            let start = clock.now
            _ = try await store.search(text)
            searches.append(clock.now - start)
        }
        #expect(searches.sorted()[950] < .milliseconds(10))
        #expect(loads.sorted()[950] < .milliseconds(10))
    }

    @Test(.enabled(if: hasFullDictionary))
    func spellingHelpIsFast() async throws {
        let suggester = try SpellSuggester(url: databaseURL)
        _ = try await suggester.suggest("warm up")
        for text in ["recieve", "definately", "accomodation", "embarassing"] {
            let time = try await ContinuousClock().measure { _ = try await suggester.suggest(text) }
            #expect(time < .milliseconds(300), "\(text)")
        }
    }
}
