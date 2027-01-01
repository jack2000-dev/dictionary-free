import Foundation
import Testing
@testable import DictionaryFree

private final class TestBundle {}

@Suite struct KeyNormalizerTests {
    private struct Example: Decodable {
        let text: String
        let key: String
        enum CodingKeys: String, CodingKey { case text = "in", key }
    }

    @Test func matchesTheDataBuild() throws {
        let url = try #require(Bundle(for: TestBundle.self).url(forResource: "keys", withExtension: "json"))
        let examples = try JSONDecoder().decode([Example].self, from: Data(contentsOf: url))
        #expect(!examples.isEmpty)
        for example in examples {
            // Compare scalars: Swift treats differently encoded accents as equal, and SQLite does not.
            let key = KeyNormalizer.key(example.text)
            #expect(Array(key.unicodeScalars) == Array(example.key.unicodeScalars), "\(example.text)")
        }
    }
}
