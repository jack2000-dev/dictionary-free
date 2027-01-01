import SwiftUI

enum Route: Hashable {
    case word(WordHit)
    /// A saved or recent word, which is stored by its text.
    case name(String)
    case saved, settings, about
}

struct HomeView: View {
    private enum Results {
        case none
        case hits([WordHit])
        case suggestions([WordHit])
        case noMatch(String)
        case failed
    }

    let services: DictionaryServices

    @Environment(UserLibrary.self) private var library
    @State private var path: [Route] = []
    @State private var query = ""
    @State private var results = Results.none
    @State private var hasFocusedOnce = false
    @FocusState private var searchIsFocused: Bool

    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if searchText.isEmpty {
                    recentWords
                } else {
                    searchResults
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Dictionary")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Search for a word"
            )
            .searchFocused($searchIsFocused)
            .searchPresentationToolbarBehavior(.avoidHidingContent)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onSubmit(of: .search) { Task { await openFirstResult() } }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink(value: Route.saved) { Label("Saved", systemImage: "bookmark") }
                        .accessibilityIdentifier("savedButton")
                    NavigationLink(value: Route.settings) { Label("Settings", systemImage: "gearshape") }
                        .accessibilityIdentifier("settingsButton")
                }
            }
            .navigationDestination(for: Route.self, destination: destination)
            .task(id: query) { await search() }
            .task { await focusSearchAtLaunch() }
        }
    }

    @ViewBuilder private var recentWords: some View {
        if !library.history.isEmpty {
            Section {
                ForEach(library.history, id: \.self) { word in
                    NavigationLink(word, value: Route.name(word))
                }
            } header: {
                ListHeading("Recent")
            }
        }
    }

    @ViewBuilder private var searchResults: some View {
        switch results {
        case .none:
            EmptyView()
        case .hits(let hits):
            ForEach(hits) { HitRow(hit: $0) }
        case .suggestions(let hits):
            Section {
                ForEach(hits) { HitRow(hit: $0) }
            } header: {
                ListHeading("Did you mean")
            }
        case .noMatch(let text):
            Text("No match for “\(text)”")
                .foregroundStyle(.secondary)
                .listRowSeparator(.hidden)
                .accessibilityIdentifier("noMatch")
        case .failed:
            Text(DictionaryServices.openFailure)
                .listRowSeparator(.hidden)
        }
    }

    @ViewBuilder private func destination(_ route: Route) -> some View {
        switch route {
        case .word(let hit): WordView(hit: hit, store: services.store)
        case .name(let word): NamedWordView(word: word, store: services.store)
        case .saved: SavedView()
        case .settings: SettingsView()
        case .about: AboutView()
        }
    }

    private func search() async {
        let text = searchText
        guard !text.isEmpty else {
            results = .none
            return
        }
        do {
            let hits = try await services.store.search(text)
            guard !Task.isCancelled else { return }
            if !hits.isEmpty {
                results = .hits(hits)
                return
            }
            // Show nothing until the spelling search ends, so "No match" does not flash.
            results = .none
            let suggestions = try await services.speller.suggest(text)
            guard !Task.isCancelled else { return }
            results = suggestions.isEmpty ? .noMatch(text) : .suggestions(suggestions)
        } catch {
            if !Task.isCancelled { results = .failed }
        }
    }

    /// Searches again, because Return can arrive before the results for the last letter.
    private func openFirstResult() async {
        let text = searchText
        guard let hit = try? await services.store.search(text).first,
              text == searchText, path.isEmpty else { return }
        path.append(.word(hit))
    }

    private func focusSearchAtLaunch() async {
        guard !hasFocusedOnce else { return }
        hasFocusedOnce = true
        // A request made before the navigation bar holds the search field is dropped.
        for _ in 0..<20 where !searchIsFocused {
            searchIsFocused = true
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}

private struct HitRow: View {
    let hit: WordHit

    var body: some View {
        NavigationLink(value: Route.word(hit)) {
            if let form = hit.formOf {
                Text("\(form) → \(hit.display)")
                    .accessibilityLabel("\(form), form of \(hit.display)")
            } else {
                Text(hit.display)
            }
        }
        .accessibilityIdentifier("result-\(hit.display)")
    }
}
