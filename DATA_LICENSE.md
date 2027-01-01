# Data licence

The `LICENSE` file covers the source code only. The dictionary database (`dictionary.sqlite`, including the test fixtures in `data/fixtures/`) is licensed under [Creative Commons Attribution-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-sa/4.0/).

The database combines and changes material from these sources:

| Source | Used for | Licence |
|---|---|---|
| [Open English WordNet 2026](https://en-word.net/), by the Open English WordNet Community, derived from [Princeton WordNet](https://wordnet.princeton.edu/) | Word list, full definitions, examples, synonyms, antonyms, related words | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) and the [WordNet License](https://wordnet.princeton.edu/license-and-commercial-use) |
| [Wiktionary](https://en.wiktionary.org/), by its contributors | Pronunciation, origins, word forms, some examples | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |
| [Simple English Wiktionary](https://simple.wiktionary.org/), by its contributors | Simple meanings and examples | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) |

Wiktionary data was extracted by [Wiktextract](https://github.com/tatuylonen/wiktextract) and published at [kaikki.org](https://kaikki.org/).

Changes made: entries were selected, shortened, merged, reordered and filtered. `data/build.py` contains every rule.

Princeton WordNet is copyright Princeton University. WordNet is provided "as is" without warranty, and the name of Princeton University may not be used in advertising or publicity for this database.

## Drawings

The drawings in `App/Assets.xcassets/Visuals/` are from [Fluent Emoji](https://github.com/microsoft/fluentui-emoji), copyright (c) Microsoft Corporation, under the MIT License.

## Photos

Photos are not part of the app or the database. They load from Wikipedia on request, and each one is shown with its author and licence.
