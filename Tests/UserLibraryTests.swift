import Foundation
import Testing
@testable import DictionaryFree

@MainActor @Suite final class UserLibraryTests {
    /// Does not exist yet, so the first write must create it.
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

    deinit { try? FileManager.default.removeItem(at: directory) }

    @Test func wordsSurviveARestart() {
        let library = UserLibrary(directory: directory)
        #expect(library.saved.isEmpty && library.history.isEmpty)
        library.toggleSaved("bridge")
        library.toggleSaved("café")
        library.recordVisit("run")

        let reopened = UserLibrary(directory: directory)
        #expect(reopened.saved == ["café", "bridge"])
        #expect(reopened.history == ["run"])
        #expect(reopened.isSaved("bridge"))

        reopened.toggleSaved("bridge")
        reopened.removeSaved("café")
        reopened.clearHistory()
        let emptied = UserLibrary(directory: directory)
        #expect(emptied.saved.isEmpty && emptied.history.isEmpty)
    }

    @Test func historyIsUniqueAndNewestFirst() {
        let library = UserLibrary(directory: directory)
        for word in ["one", "two", "one", "one", "three"] { library.recordVisit(word) }
        #expect(library.history == ["three", "one", "two"])
    }

    @Test func historyKeepsTheNewest200() {
        let library = UserLibrary(directory: directory)
        for number in 1...205 { library.recordVisit("word \(number)") }
        #expect(library.history.count == 200)
        #expect(library.history.first == "word 205")
        #expect(library.history.last == "word 6")
    }

    @Test func corruptFileIsSetAside() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "library.json")
        let corrupt = directory.appending(path: "library.corrupt.json")
        for content in ["first", "second"] {
            try Data(content.utf8).write(to: file)
            let library = UserLibrary(directory: directory)
            #expect(library.saved.isEmpty)
            #expect(try String(contentsOf: corrupt, encoding: .utf8) == content)
            library.toggleSaved("bridge")
            #expect(UserLibrary(directory: directory).saved == ["bridge"])
        }
    }
}
