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

## Release

1. Join the [Apple Developer Program](https://developer.apple.com/programs/) and register your iPhone under Certificates, Identifiers & Profiles > Devices. Automatic signing can fail for an account with no device.
2. In App Store Connect, create the app with bundle ID `io.github.jack2000-dev.dictionaryfree` and the text in `store/listing.md`.
3. Under Users and Access > Integrations, create a team API key with the Admin role. Then add the four secrets:

   ```sh
   gh secret set ASC_KEY_ID
   gh secret set ASC_ISSUER_ID
   gh secret set ASC_KEY_P8 < AuthKey_XXXX.p8
   gh secret set APPLE_TEAM_ID
   ```

4. Run `gh workflow run release.yml`. The build appears in TestFlight after Apple processes it.

To change the dictionary data, run `gh workflow run data.yml`, then put the hash from the run summary in `data/dictionary.sha256`.

## Licence

Code: MIT (`LICENSE`). Dictionary data: CC BY-SA 4.0 (`DATA_LICENSE.md`).
