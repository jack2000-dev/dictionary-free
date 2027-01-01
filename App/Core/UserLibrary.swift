import Foundation
import Observation
import os

/// The user's saved words and history. Words are stored as displayed, because IDs change when the dictionary does.
@MainActor @Observable final class UserLibrary {
    private static let historyLimit = 200

    /// Newest first.
    private(set) var saved: [String] = []
    /// Newest first, each word once.
    private(set) var history: [String] = []

    @ObservationIgnored private let directory: URL
    private var file: URL { directory.appending(path: "library.json") }

    private struct Contents: Codable {
        var saved: [String]
        var history: [String]
    }

    init(directory: URL = .applicationSupportDirectory) {
        self.directory = directory
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { return }
        do {
            let contents = try JSONDecoder().decode(Contents.self, from: Data(contentsOf: file))
            saved = contents.saved
            history = contents.history
        } catch {
            log("read", error)
            setAsideCorruptFile()
        }
    }

    func isSaved(_ word: String) -> Bool { saved.contains(word) }

    func toggleSaved(_ word: String) {
        if isSaved(word) {
            removeSaved(word)
        } else {
            saved.insert(word, at: 0)
            write()
        }
    }

    func removeSaved(_ word: String) {
        saved.removeAll { $0 == word }
        write()
    }

    func recordVisit(_ word: String) {
        guard history.first != word else { return }
        history.removeAll { $0 == word }
        history.insert(word, at: 0)
        if history.count > Self.historyLimit { history.removeLast() }
        write()
    }

    func clearHistory() {
        history = []
        write()
    }

    private func write() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(Contents(saved: saved, history: history)).write(to: file, options: .atomic)
        } catch {
            log("save", error)
        }
    }

    private func setAsideCorruptFile() {
        let corrupt = directory.appending(path: "library.corrupt.json")
        do {
            if FileManager.default.fileExists(atPath: corrupt.path(percentEncoded: false)) {
                try FileManager.default.removeItem(at: corrupt)
            }
            try FileManager.default.moveItem(at: file, to: corrupt)
        } catch {
            log("set aside", error)
        }
    }

    private func log(_ action: String, _ error: any Error) {
        Logger().error("Could not \(action) the library: \(error)")
    }
}
