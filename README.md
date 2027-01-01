# Dictionary Free

A free English dictionary for iPhone. It works offline and has no accounts, ads, analytics or tracking.

- **App:** Swift 6, SwiftUI and the system SQLite library, with no third-party dependencies (`App/`)
- **Data:** built by `data/build.py` from Open English WordNet, Wiktionary and Simple English Wiktionary; the format is in `data/SCHEMA.md`

## Build

```sh
brew install xcodegen
scripts/fetch-data.sh
xcodegen
open DictionaryFree.xcodeproj
```

Without Xcode, `scripts/typecheck.sh` type-checks the app using only the Command Line Tools.

Run the data tests with `python3 -m unittest discover data`.

## Licence

Code: MIT (`LICENSE`). Dictionary data: CC BY-SA 4.0 (`DATA_LICENSE.md`).
