import Foundation

/// Finds the words closest to a misspelled one.
actor SpellSuggester {
    private static let resultLimit = 4

    private let allKeys: Statement
    private let wordByID: Statement
    private var words: WordList?

    /// Every key joined in one byte array, because 100,000 separate strings are slow to load and compare.
    private struct WordList {
        var bytes: [UInt8] = []
        /// Word `n` is `bytes[starts[n]..<starts[n + 1]]`.
        var starts: [Int] = [0]
        var ids: [Int] = []
        var ranks: [Int] = []
        var letterSets: [UInt32] = []
    }

    init(url: URL) throws {
        let database = try Database(url: url)
        allKeys = try Statement(database, """
            SELECT id, rank, key FROM word WHERE flags & 1 = 0 AND instr(key, ' ') = 0
            """)
        wordByID = try Statement(database, "SELECT id, display, flags FROM word WHERE id = ?1")
    }

    func suggest(_ text: String) async throws -> [WordHit] {
        let input = Array(KeyNormalizer.key(text.trimmingCharacters(in: .whitespacesAndNewlines)).utf8)
        guard input.count >= 3 else { return [] }
        // Nearly every short word is within two edits of any other.
        let maxDistance = input.count < 5 ? 1 : 2

        let words = try loadedWords()
        var matches: [(distance: Int, rank: Int, id: Int)] = []
        var matcher = Matcher(input: input, maxDistance: maxDistance)
        let letters = input.withUnsafeBytes(Self.letterSet)
        try words.bytes.withUnsafeBufferPointer { bytes in
            var index = 0
            while index < words.ids.count {
                if index % 1000 == 0 { try Task.checkCancellation() }
                let start = words.starts[index]
                let count = words.starts[index + 1] - start
                // One edit adds at most one letter and removes at most one, so this skips most words cheaply.
                if abs(count - input.count) <= maxDistance,
                   (words.letterSets[index] & ~letters).nonzeroBitCount <= maxDistance,
                   (letters & ~words.letterSets[index]).nonzeroBitCount <= maxDistance,
                   let distance = matcher.distance(to: bytes.baseAddress! + start, count: count) {
                    matches.append((distance, words.ranks[index], words.ids[index]))
                }
                index += 1
            }
        }
        matches.sort { ($0.distance, -$0.rank, $0.id) < ($1.distance, -$1.rank, $1.id) }

        var hits: [WordHit] = []
        for match in matches.prefix(Self.resultLimit) {
            try wordByID.forEachRow([.int(match.id)]) { hits.append(WordHit($0)) }
        }
        return hits
    }

    private func loadedWords() throws -> WordList {
        if let words { return words }
        var list = WordList()
        try allKeys.forEachRow { row in
            list.ids.append(row.int(0))
            list.ranks.append(row.int(1))
            let key = row.bytes(2)
            list.letterSets.append(Self.letterSet(key))
            list.bytes.append(contentsOf: key)
            list.starts.append(list.bytes.count)
        }
        words = list
        return list
    }

    private static func letterSet(_ key: UnsafeRawBufferPointer) -> UInt32 {
        var letters: UInt32 = 0
        var index = 0
        while index < key.count {
            letters |= 1 << UInt32(key[index] & 31)
            index += 1
        }
        return letters
    }
}

/// Counts the insertions, deletions, substitutions and swaps of neighbours between two words.
private struct Matcher {
    private let input: [UInt8]
    private let maxDistance: Int
    private let tooFar: Int
    // The last three rows of the edit table, one column per input byte.
    private var beforePrevious: [Int]
    private var previous: [Int]
    private var current: [Int]

    init(input: [UInt8], maxDistance: Int) {
        self.input = input
        self.maxDistance = maxDistance
        tooFar = maxDistance + 1
        beforePrevious = Array(repeating: 0, count: input.count + 1)
        previous = beforePrevious
        current = beforePrevious
    }

    /// The distance to `word`, or nil above the maximum. The lengths must differ by at most the maximum.
    mutating func distance(to word: UnsafePointer<UInt8>, count: Int) -> Int? {
        for column in 0...min(input.count, maxDistance + 1) { previous[column] = column }

        var row = 1
        while row <= count {
            // Cells further than the maximum from the diagonal can never lead to a match.
            let first = max(1, row - maxDistance)
            let last = min(input.count, row + maxDistance)
            current[first - 1] = first == 1 ? row : tooFar
            var best = current[first - 1]
            var column = first
            while column <= last {
                let same = word[row - 1] == input[column - 1]
                var cost = previous[column - 1] + (same ? 0 : 1)
                cost = min(cost, previous[column] + 1, current[column - 1] + 1)
                if row > 1, column > 1, word[row - 1] == input[column - 2], word[row - 2] == input[column - 1] {
                    cost = min(cost, beforePrevious[column - 2] + 1)
                }
                current[column] = cost
                best = min(best, cost)
                column += 1
            }
            if best > maxDistance { return nil }
            if last < input.count { current[last + 1] = tooFar }
            swap(&beforePrevious, &previous)
            swap(&previous, &current)
            row += 1
        }
        let distance = previous[input.count]
        return distance <= maxDistance ? distance : nil
    }
}
