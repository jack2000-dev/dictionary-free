import SwiftUI

struct AboutView: View {
    private static let appName = "Dictionary Free"
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(Self.appName)
                    .font(.largeTitle)
                    .fontDesign(.serif)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("aboutHeading")
                Text("Version \(Self.version)")
                    .foregroundStyle(.secondary)
                Text("A free English dictionary that works offline. It has no accounts, no ads and no tracking.")
                Text("[Source code](https://github.com/jack2000-dev/dictionary-free)")
                Text("[Download the database](https://github.com/jack2000-dev/dictionary-free/releases/tag/data-v1)")
                Text("[Privacy](https://jack2000-dev.github.io/dictionary-free/privacy.html)")

                dictionaryData
                drawingsAndPhotos

                SectionHeading("WordNet licence")
                Text(Self.wordNetNotice).font(.footnote)
                SectionHeading("Fluent Emoji licence")
                Text(Self.fluentEmojiNotice).font(.footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("About & Sources")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var dictionaryData: some View {
        SectionHeading("Dictionary data")
        Text("The dictionary database is licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). It combines and changes material from these sources:")
        Text("[Open English WordNet 2026](https://en-word.net/), by the Open English WordNet Community, derived from [Princeton WordNet](https://wordnet.princeton.edu/). Used for the word list, full definitions, examples, synonyms, antonyms and related words. Licences: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) and the [WordNet License](https://wordnet.princeton.edu/license-and-commercial-use).")
        Text("[Wiktionary](https://en.wiktionary.org/), by its contributors. Used for pronunciation, origins, word forms and some examples. Licence: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).")
        Text("[Simple English Wiktionary](https://simple.wiktionary.org/), by its contributors. Used for simple meanings and examples. Licence: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).")
        Text("Wiktionary data was extracted by [Wiktextract](https://github.com/tatuylonen/wiktextract) and published at [kaikki.org](https://kaikki.org/).")
        Text("Changes made: entries were selected, shortened, merged, reordered and filtered. The [build program](https://github.com/jack2000-dev/dictionary-free/blob/main/data/build.py) contains every rule.")
    }

    @ViewBuilder private var drawingsAndPhotos: some View {
        SectionHeading("Drawings")
        Text("The drawings are from [Fluent Emoji](https://github.com/microsoft/fluentui-emoji), copyright (c) Microsoft Corporation, under the MIT License below.")
        SectionHeading("Photos")
        Text("Photos are not part of the app. They load from Wikipedia only when you ask for one, and each is shown with its author and licence.")
    }

    /// From `WNDB_License.txt` in Open English WordNet 2026. It must appear on all copies of the database.
    private static let wordNetNotice = """
        This software and database is being provided to you, the LICENSEE, by the Open English Wordnet team under the Creative Commons Attribution 4.0 International License (CC-BY 4.0).

        Open English Wordnet 2026 Copyright 2026 by the Open English Wordnet team.

        Permission to use, copy, modify and distribute this software and database and its documentation for any purpose and without fee or royalty is hereby granted, provided that you agree to comply with the following copyright notice and statements, including the disclaimer, and that the same appear on ALL copies of the software, database and documentation, including modifications that you make for internal use or for distribution.

        WordNet 3.1 Copyright 2011 by Princeton University. All rights reserved.

        THIS SOFTWARE AND DATABASE IS PROVIDED "AS IS" AND PRINCETON UNIVERSITY MAKES NO REPRESENTATIONS OR WARRANTIES, EXPRESS OR IMPLIED. BY WAY OF EXAMPLE, BUT NOT LIMITATION, PRINCETON UNIVERSITY MAKES NO REPRESENTATIONS OR WARRANTIES OF MERCHANTABILITY OR FITNESS FOR ANY PARTICULAR PURPOSE OR THAT THE USE OF THE LICENSED SOFTWARE, DATABASE OR DOCUMENTATION WILL NOT INFRINGE ANY THIRD PARTY PATENTS, COPYRIGHTS, TRADEMARKS OR OTHER RIGHTS.

        The name of Princeton University or Princeton may not be used in advertising or publicity pertaining to distribution of the software and/or database. Title to copyright in this software, database and any associated documentation shall at all times remain with Princeton University and LICENSEE agrees to preserve same.
        """

    private static let fluentEmojiNotice = """
        MIT License

        Copyright (c) Microsoft Corporation.

        Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

        The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

        THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE
        """
}
