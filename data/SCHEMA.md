# Dictionary database, schema version 1

The contract between `data/build.py` and `App/Core/`.

```sql
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE word(id INTEGER PRIMARY KEY, key TEXT NOT NULL, display TEXT NOT NULL,
                  rank INTEGER NOT NULL, flags INTEGER NOT NULL);
CREATE INDEX word_key ON word(key, rank DESC);
CREATE TABLE form(key TEXT NOT NULL, word_id INTEGER NOT NULL, PRIMARY KEY(key, word_id)) WITHOUT ROWID;
CREATE TABLE block(id INTEGER PRIMARY KEY, body BLOB NOT NULL);
```

- `meta` keys: `schema_version` (`1`), `built_at` (ISO 8601 UTC), `word_count`, `source_oewn`, `source_simple`, `source_wiktionary`.
- `word.flags`: bit 1 = offensive, bit 2 = photo allowed.
- Words are every Open English WordNet entry, plus the grammar words in `data/grammar_words.csv` (`the`, `because`, `isn't`) that have a Simple Wiktionary meaning. Grammar words have no `p`.
- Two words can share a key, such as `Polish` and `polish`, or `or` and `OR`.
- Word IDs are contiguous, start at 0, and follow `(key, display)` order.
- The entry for a word is element `id % 64` of block `id / 64`.
- `block.body` is a raw deflate stream (Python `wbits=-15`) of a UTF-8 JSON array.

## Key normalisation

Applied to `word.key`, `form.key` and every search. Python and Swift must match exactly, scalar by scalar:

1. Unicode NFKD.
2. Remove scalars whose canonical combining class is not 0.
3. Lowercase each scalar on its own (no final-sigma context rule).
4. Replace `’` (U+2019) with `'`.

Whitespace is not trimmed here; search trims its input first. `data/fixtures/keys.json` is a JSON array of `{"in": "...", "key": "..."}` used by both test suites.

## Entry JSON

Empty fields are omitted, so every field is optional.

```json
{"i": [{"l": "US", "t": "/…/"}],
 "m": [{"p": "noun", "d": [{"t": "…", "e": ["…"]}]}],
 "p": [{"p": "noun", "s": [{"t": "…", "e": [], "s": [], "a": [], "r": []}], "x": []}],
 "o": ["…"],
 "v": "emoji_1f309"}
```

| Field | Meaning |
|---|---|
| `i` | IPA: label `l` (`US`, `UK`, or absent), text `t` |
| `m` | Simple meanings per part of speech `p`: definitions `d` with text `t` and examples `e` |
| `p` | Full definitions per part of speech `p`: senses `s` with text `t`, examples `e`, synonyms `s`, antonyms `a`, related `r`; extra examples `x` |
| `o` | Origins |
| `v` | Drawing asset name |

Parts of speech: `noun`, `verb`, `adjective`, `adverb` in `p`; `m` may also hold `preposition`, `conjunction`, `determiner`, `pronoun`, `interjection`, `contraction`, `abbreviation`, `phrase`, `symbol`, `prefix` and `suffix`.
