import Foundation

/// Searches the bundled dictionary and loads entries from it.
actor DictionaryStore {
    private static let resultLimit = 30
    private static let wordsPerBlock = 64
    private static let cachedBlocks = 8

    private let exactMatches: Statement
    private let formMatches: Statement
    private let prefixMatches: Statement
    private let blockBody: Statement
    /// Most recently used last.
    private var blocks: [(id: Int, entries: [Entry])] = []

    init(url: URL) throws {
        let database = try Database(url: url)
        let limit = Self.resultLimit
        exactMatches = try Statement(database, """
            SELECT id, display, flags FROM word WHERE key = ?1
            ORDER BY display = ?2 DESC, rank DESC, id LIMIT \(limit)
            """)
        formMatches = try Statement(database, """
            SELECT id, display, flags FROM form JOIN word ON id = word_id WHERE form.key = ?1 AND flags & 1 = 0
            ORDER BY rank DESC, id LIMIT \(limit)
            """)
        prefixMatches = try Statement(database, """
            SELECT id, display, flags FROM word WHERE key >= ?1 AND key < ?2 AND flags & 1 = 0
            ORDER BY rank DESC, id LIMIT \(limit)
            """)
        blockBody = try Statement(database, "SELECT body FROM block WHERE id = ?1")
    }

    /// Exact matches, then words that have `text` as a form, then words that start with it.
    /// Offensive words appear only as exact matches.
    func search(_ text: String) throws -> [WordHit] {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = KeyNormalizer.key(text)
        guard !key.isEmpty else { return [] }

        var hits: [WordHit] = []
        var seen: Set<Int> = []
        func add(_ statement: Statement, _ values: [Statement.Value], formOf: String? = nil) throws {
            guard hits.count < Self.resultLimit else { return }
            try statement.forEachRow(values) { row in
                if hits.count < Self.resultLimit, seen.insert(row.int(0)).inserted {
                    hits.append(WordHit(row, formOf: formOf))
                }
            }
        }
        try add(exactMatches, [.text(key), .text(text)])
        try add(formMatches, [.text(key)], formOf: text)
        try add(prefixMatches, [.text(key), .text(key + "\u{10FFFF}")])
        return hits
    }

    /// The word displayed as `text`, or else the best word with the same key.
    func lookup(_ text: String) throws -> WordHit? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var hits: [WordHit] = []
        try exactMatches.forEachRow([.text(KeyNormalizer.key(text)), .text(text)]) { hits.append(WordHit($0)) }
        return hits.first
    }

    func entry(id: Int) throws -> Entry {
        let entries = try block(id / Self.wordsPerBlock)
        let index = id % Self.wordsPerBlock
        guard entries.indices.contains(index) else { throw DictionaryError.noEntry(id) }
        return entries[index]
    }

    private func block(_ id: Int) throws -> [Entry] {
        if let index = blocks.firstIndex(where: { $0.id == id }) {
            let block = blocks.remove(at: index)
            blocks.append(block)
            return block.entries
        }
        var entries: [Entry] = []
        try blockBody.forEachRow([.int(id)]) { row in
            do {
                let body = Data(row.bytes(0)) as NSData
                let json = try body.decompressed(using: .zlib) as Data
                entries = try JSONDecoder().decode([Entry].self, from: json)
            } catch {
                throw DictionaryError.badBlock(id)
            }
        }
        if blocks.count == Self.cachedBlocks { blocks.removeFirst() }
        blocks.append((id, entries))
        return entries
    }
}

extension WordHit {
    /// Reads a row that starts with the columns `id, display, flags`.
    init(_ row: Statement, formOf: String? = nil) {
        self.init(id: row.int(0), display: row.text(1), flags: row.int(2), formOf: formOf)
    }
}
