import SwiftUI

struct WordView: View {
    let hit: WordHit
    let store: DictionaryStore

    @Environment(UserLibrary.self) private var library
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric private var drawingSize = 72.0
    @State private var page: WordPage?
    @State private var loadFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                if let page {
                    ForEach(page.parts) { PartView(part: $0) }
                    RelatedWordsView(title: "Synonyms", words: page.synonyms)
                    RelatedWordsView(title: "Antonyms", words: page.antonyms)
                    RelatedWordsView(title: "Related", words: page.related)
                    if !page.origins.isEmpty {
                        SectionHeading("Origin")
                        ForEach(page.origins, id: \.self) { Text($0) }
                    }
                    if !hit.isOffensive {
                        PicturesView(word: hit.display, allowsPhoto: hit.allowsPhoto)
                    }
                } else if loadFailed {
                    Text(DictionaryServices.openFailure)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle(hit.display)
        .navigationBarTitleDisplayMode(.inline)
        // The word is already the page heading; the title still names this page in the back menu.
        .toolbar(removing: .title)
        .toolbar {
            let isSaved = library.isSaved(hit.display)
            Button(
                isSaved ? "Remove from Saved" : "Save",
                systemImage: isSaved ? "bookmark.fill" : "bookmark"
            ) {
                library.toggleSaved(hit.display)
            }
            .accessibilityIdentifier("saveButton")
        }
        .task {
            // This also runs when the user comes back from a nested page.
            guard page == nil else { return }
            library.recordVisit(hit.display)
            do {
                page = try await WordPage.load(hit, from: store)
            } catch {
                loadFailed = !Task.isCancelled
            }
        }
    }

    private var header: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 6) {
                Text(hit.display)
                    .font(.largeTitle)
                    .fontDesign(.serif)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("wordHeading")
                if let page {
                    ForEach(page.pronunciations.indices, id: \.self) { index in
                        PronunciationView(pronunciation: page.pronunciations[index])
                    }
                }
                if hit.isOffensive {
                    Text("Offensive")
                        .font(.subheadline.bold())
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("offensiveLabel")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let drawing = page?.drawing {
                Image(drawing)
                    .resizable()
                    .scaledToFit()
                    .frame(width: drawingSize, height: drawingSize)
                    .accessibilityLabel("Drawing of \(hit.display)")
            }
        }
    }
}

/// The page of a word known only by its text.
struct NamedWordView: View {
    let word: String
    let store: DictionaryStore

    @State private var hit: WordHit?
    @State private var isMissing = false

    var body: some View {
        if let hit {
            WordView(hit: hit, store: store)
        } else {
            Text(isMissing ? "“\(word)” is no longer in the dictionary." : "")
                .padding()
                .task {
                    hit = try? await store.lookup(word)
                    isMissing = hit == nil
                }
        }
    }
}

private struct PronunciationView: View {
    let pronunciation: Entry.Pronunciation

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let label = pronunciation.label {
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(pronunciation.text ?? "")
        }
        .accessibilityElement(children: .combine)
    }
}

private struct PartView: View {
    private static let shortCount = 4

    let part: WordPage.Part
    @State private var isExpanded = false

    var body: some View {
        if !part.name.isEmpty {
            SectionHeading(part.name.capitalized)
        }
        if part.simple.isEmpty {
            DefinitionList(definitions: isExpanded ? part.full : Array(part.full.prefix(Self.shortCount)))
            if part.full.count > Self.shortCount, !isExpanded {
                Button("Show all") { isExpanded = true }
                    .frame(minHeight: 44)
            }
        } else {
            DefinitionList(definitions: part.simple)
            if !part.full.isEmpty {
                Button { isExpanded.toggle() } label: {
                    HStack(spacing: 6) {
                        Text("More definitions")
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .imageScale(.small)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
                if isExpanded {
                    DefinitionList(definitions: part.full)
                }
            }
        }
        ForEach(part.extraExamples, id: \.self) { ExampleText($0) }
    }
}

private struct DefinitionList: View {
    let definitions: [WordPage.Definition]

    var body: some View {
        ForEach(definitions.indices, id: \.self) { index in
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(index + 1).")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(definitions[index].text)
                    ForEach(definitions[index].examples, id: \.self) { ExampleText($0) }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct ExampleText: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .italic()
            .foregroundStyle(.secondary)
    }
}

private struct RelatedWordsView: View {
    private static let shortCount = 24

    let title: String
    let words: [WordPage.RelatedWord]
    @State private var isExpanded = false

    var body: some View {
        if !words.isEmpty {
            SectionHeading(title)
            FlowLayout {
                ForEach(isExpanded ? words : Array(words.prefix(Self.shortCount))) { word in
                    if let hit = word.hit {
                        NavigationLink(value: Route.word(hit)) {
                            Text(word.text)
                                .frame(minHeight: 44)
                                .contentShape(.rect)
                        }
                        .accessibilityIdentifier("link-\(title)")
                    } else {
                        Text(word.text)
                            .frame(minHeight: 44)
                    }
                }
            }
            if words.count > Self.shortCount, !isExpanded {
                Button("Show all") { isExpanded = true }
                    .frame(minHeight: 44)
            }
        }
    }
}
