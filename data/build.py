#!/usr/bin/env python3
"""Builds dictionary.sqlite. The output format is described in data/SCHEMA.md.

Full build:
  python3 data/build.py --oewn .cache/oewn.zip --simple .cache/simple.jsonl.gz \\
    --wiktionary .cache/wiktionary.jsonl.gz --out dictionary.sqlite

Test fixture:
  python3 data/build.py --oewn data/fixtures/oewn.zip --simple data/fixtures/simple.jsonl.gz \\
    --wiktionary data/fixtures/wiktionary.jsonl.gz --visuals data/fixtures/visuals.csv \\
    --min-words 150 --out data/fixtures/fixture.sqlite
"""
import argparse
import collections
import csv
import datetime
import gzip
import hashlib
import json
import math
import os
import re
import sqlite3
import sys
import unicodedata
import zipfile
import zlib
from pathlib import Path

DATA = Path(__file__).resolve().parent
BLOCK_SIZE = 64
OFFENSIVE, PHOTO = 1, 2

WORDNET_POS = {"n": "noun", "v": "verb", "a": "adjective", "s": "adjective", "r": "adverb"}
WIKTIONARY_POS = {"noun": "noun", "name": "noun", "verb": "verb", "adj": "adjective", "adv": "adverb"}
# Every code must be listed, so that an unknown one stops the build instead of reaching the app.
SIMPLE_POS = WIKTIONARY_POS | {
    "prep": "preposition", "pron": "pronoun", "conj": "conjunction", "det": "determiner",
    "intj": "interjection", "abbrev": "abbreviation", "contraction": "contraction",
    "phrase": "phrase", "symbol": "symbol", "prefix": "prefix", "suffix": "suffix",
}
OFFENSIVE_TAGS = {"vulgar", "offensive", "slur"}
UNSUITABLE_EXAMPLE_TAGS = OFFENSIVE_TAGS | {"derogatory"}
# Simple Wiktionary tags are free text, such as "often offensive" or "derogatory, racial slur".
UNSUITABLE_SIMPLE_TAG = re.compile(r"vulgar|offensive|slur|derogatory|taboo", re.IGNORECASE)
PROFANITY = re.compile(
    r"\b(?:\w*fuck\w*|(?:\w*[^\Wmi])?shit(?:s|ty|ting|head|hole)?|cunts?|nigg(?:er|a)s?|bitch(?:es|y)?|whores?|sluts?"
    r"|faggots?|cocksuck\w*|(?:ass|arse)holes?|dickheads?|wank(?:er|ers|ing|s)?|twats?|blow ?jobs?|pussy|tits)\b",
    re.IGNORECASE,
)
OFFENSIVE_DEFINITION = re.compile(r"ethnic slur|offensive term|obscene")
FORM_TAGS = {"plural", "past", "participle", "present", "third-person", "comparative", "superlative"}
PHOTO_TOPICS = {"noun.animal", "noun.plant", "noun.food", "noun.artifact", "noun.object", "noun.substance"}
US_TAGS = {"General-American", "US"}
UK_TAGS = {"Received-Pronunciation", "UK"}
MAX_ORIGIN = 600
# A full stop after one of these, or after a single letter, does not end a sentence.
ABBREVIATION = re.compile(r"(?:\b(?:\w|ca|cf|e\.g|i\.e|etc|esp|lit|vs|St|Mr|Mrs|Dr|Prof|No|vol|pp|fl))$")


class BuildError(Exception):
    pass


def normalize_key(text):
    if text.isascii():
        return text.lower()
    return "".join(
        char.lower() for char in unicodedata.normalize("NFKD", text) if not unicodedata.combining(char)
    ).replace("’", "'")


def clean(text):
    return " ".join(text.split())


def unique(items):
    return list(dict.fromkeys(items))


def compact(**fields):
    return {name: value for name, value in fields.items() if value}


# Sources

def load_wordnet(path):
    """Returns the entries and synsets, with each synset's topic stored under "topic"."""
    entries, synsets = {}, {}
    with zipfile.ZipFile(path) as archive:
        for name in archive.namelist():
            stem = Path(name).stem
            if not name.endswith(".json") or stem == "frames":
                continue
            content = json.loads(archive.read(name))
            if stem.startswith("entries-"):
                entries.update(content)
            else:
                for synset in content.values():
                    synset["topic"] = stem
                synsets.update(content)
    return entries, synsets


def simple_gloss(text, word):
    """Returns the cleaned text, or "" for a placeholder."""
    # The template for negative forms is broken on Simple Wiktionary for some words, such as "isn't".
    if text.startswith(":Template:unsure") and word.endswith("n't"):
        base = {"shan't": "shall"}.get(word, word[:-3])
        return f"The negative form of {base}; {base} not."
    if "needs someone to add" in text or "Template:" in text:
        return ""
    return strip_markup(text)


def load_simple(path, headwords, grammar):
    """Returns word -> {"m": simple meanings by part of speech, "sounds": [...]}."""
    words = {}
    with gzip.open(path, "rt", encoding="utf-8") as lines:
        for line in lines:
            record = json.loads(line)
            if record.get("word") not in headwords or record.get("lang_code") != "en":
                continue
            word = words.setdefault(record["word"], {"m": {}, "sounds": []})
            word["sounds"] += record.get("sounds", [])
            part = SIMPLE_POS[record["pos"]]
            if part in ("preposition", "determiner"):
                part = grammar.get(record["word"]) or part
            for sense in record.get("senses", []):
                text = simple_gloss(clean((sense.get("glosses") or [""])[-1]), record["word"])
                if not text:
                    continue
                examples = []
                if not any(UNSUITABLE_SIMPLE_TAG.search(tag) for tag in sense.get("raw_tags", []) + sense.get("tags", [])):
                    examples = unique(strip_markup(e["text"]) for e in sense.get("examples", []) if e.get("text", "").strip())
                definitions = word["m"].setdefault(part, [])
                if all(definition["t"] != text for definition in definitions):
                    definitions.append(compact(t=text, e=examples))
    return words


def load_wiktionary(path, headwords):
    """Streams the file and keeps only the fields that the build needs."""
    words = {}
    with gzip.open(path, "rb") as lines:
        for line in lines:
            if b'"lang_code": "en"' not in line and b'"lang_code":"en"' not in line:
                continue
            record = json.loads(line)
            # The text above also occurs inside records for other languages.
            if record.get("lang_code") != "en" or record.get("word") not in headwords:
                continue
            word = words.setdefault(
                record["word"], {"sounds": [], "origins": [], "examples": {}, "forms": set(), "senses": 0, "offensive": 0}
            )
            word["sounds"] += [
                {"ipa": sound["ipa"], "tags": sound.get("tags", [])} for sound in record.get("sounds", []) if is_ipa(sound)
            ]
            origin = clean_origin(record.get("etymology_text", ""), record["word"])
            if origin and origin not in word["origins"] and len(word["origins"]) < 3:
                word["origins"].append(origin)
            word["forms"].update(
                form["form"] for form in record.get("forms", []) if FORM_TAGS.intersection(form.get("tags", []))
            )
            for sense in record.get("senses", []):
                tags = sense.get("tags", [])
                word["senses"] += 1
                word["offensive"] += is_offensive_sense(tags)
                part = WIKTIONARY_POS.get(record.get("pos"))
                if part and UNSUITABLE_EXAMPLE_TAGS.isdisjoint(tags):
                    word["examples"].setdefault(part, []).extend(usage_examples(sense))
    return words


def usage_examples(sense):
    """Only invented examples. Quotations may be copyrighted, so they are never used."""
    return [
        strip_markup(example["text"])
        for example in sense.get("examples", [])
        if example.get("type") == "example" and "ref" not in example and example.get("text", "").strip()
    ]


# Fields

def strip_markup(text):
    """Removes wiki markup that the extraction left behind, mostly from links and templates with typing mistakes."""
    text = re.sub(r"\{[{\[][^{}]*\}+|\{[^{}]*\}\}", "", text)
    text = re.sub(r"\{\{\w*|\w*\}\}|^\}", "", text)
    text = re.sub(r"\[\[(?:[^\[\]|]*\|)?([^\[\]]*)\]\]?", r"\1", text).replace("[[", "").replace("]]", "")
    if text.count("[") != text.count("]"):
        text = re.sub(r"[\[\]]", "", text)
    return re.sub(r"\.? \.$", ".", clean(text))


def is_offensive_sense(tags):
    if "offensive" in tags and ("sometimes" in tags or "possibly" in tags):
        tags = [tag for tag in tags if tag != "offensive"]
    return not OFFENSIVE_TAGS.isdisjoint(tags)


def is_ipa(sound):
    ipa = sound.get("ipa", "")
    return len(ipa) > 2 and ipa.startswith("/") and ipa.endswith("/")


def choose_ipa(*sources):
    """Takes the first source that has a US, UK or untagged pronunciation."""
    for sounds in sources:
        sounds = [(sound["ipa"], sound.get("tags", [])) for sound in sounds if is_ipa(sound)]
        chosen = []
        for label, accepted in (("US", US_TAGS), ("UK", UK_TAGS)):
            text = next((ipa for ipa, tags in sounds if accepted.intersection(tags)), None)
            if text:
                chosen.append({"l": label, "t": text})
        if not chosen:
            chosen = [{"t": ipa} for ipa, tags in sounds if not tags][:1]
        if chosen:
            return chosen
    return []


def wordnet_sounds(entry):
    labels = {"US": ["US"], "GB": ["UK"]}
    return [
        {"ipa": f"/{sound['value'].strip('/')}/", "tags": labels.get(sound["variety"], [sound["variety"]]) if "variety" in sound else []}
        for part in entry.values()
        for sound in part.get("pronunciation", [])
    ]


def clean_origin(text, word):
    lines = [clean(line) for line in text.split("\n")]
    if "Etymology tree" in lines:
        start = lines.index("Etymology tree")
        ends = [index for index, line in enumerate(lines) if index > start and line == f"English {word}"]
        lines = lines[:start] + (lines[ends[-1] + 1:] if ends else [])
    # Wiktionary shows what follows this heading as a folded list of words in other languages.
    for index, line in enumerate(lines):
        if re.fullmatch(r"cognates(, etc\.?)?:?", line, re.IGNORECASE):
            lines = lines[:index]
            break
    # "PIE word *swé" is a heading for words from Proto-Indo-European, not part of a sentence.
    return shorten(clean(re.sub(r"PIE word(?: \*\S+)+", "", clean(" ".join(lines)))))


def shorten(text):
    if len(text) <= MAX_ORIGIN:
        return text
    head = text[:MAX_ORIGIN]
    for end in reversed(list(re.finditer(r"[.!?][\"”’)]*(?=\s)", head))):
        if not ABBREVIATION.search(head[:end.start()]):
            return head[:end.end()]
    return head[:head.rfind(" ")].rstrip(" ,;:(") + "…"


def merge_parts(entry):
    """Returns part of speech -> sense list; the part with the most senses comes first."""
    parts = {}
    for name, part in entry.items():
        parts.setdefault(WORDNET_POS[name[0]], []).extend(part["sense"])
    return dict(sorted(parts.items(), key=lambda item: -len(item[1])))


def wordnet_examples(synset):
    return unique(clean(e if isinstance(e, str) else e["text"]) for e in synset.get("example", []))


def definition(synset):
    return clean("; ".join(synset["definition"]))


def build_sense(word, sense, synsets, sense_words, allowed, suitable):
    synset = synsets[sense["synset"]]
    synonyms = [member for member in synset["members"] if member != word and allowed(member)]
    antonyms = unique(
        sense_words.get(target) or target.split("%")[0].replace("_", " ") for target in sense.get("antonym", [])
    )
    related = unique(
        member
        for relation in ("similar", "hypernym")
        for target in synset.get(relation, [])
        if target in synsets
        for member in synsets[target]["members"]
    )
    return compact(
        t=definition(synset),
        e=suitable(wordnet_examples(synset))[:2],
        s=synonyms[:8],
        a=[antonym for antonym in antonyms if allowed(antonym)],
        r=[member for member in related if member != word and member not in synonyms and allowed(member)][:12],
    )


def count_words(synsets):
    """Counts the words in WordNet's own texts, which shows how common a grammar word is."""
    return collections.Counter(
        word
        for synset in synsets.values()
        for text in [definition(synset), *wordnet_examples(synset)]
        for word in re.findall(r"[a-z']+", text.lower())
    )


def grammar_rank(word, simple, counts):
    """Ranks a word that WordNet lacks by its simple meanings, plus up to about 500 for very common words."""
    definitions = [definition for group in simple["m"].values() for definition in group]
    examples = sum(len(definition.get("e", [])) for definition in definitions)
    return base_rank(word, len(definitions), examples, True) + round(100 * math.log10(1 + counts[word.lower()]))


def wordnet_rank(word, parts, synsets, in_simple):
    senses = sum(len(senses) for senses in parts.values())
    examples = sum(len(synsets[s["synset"]].get("example", [])) for senses in parts.values() for s in senses)
    return base_rank(word, senses, examples, in_simple)


def base_rank(word, senses, examples, in_simple):
    return (
        100 * in_simple + 20 * min(senses, 20) + 5 * min(examples, 20) - 3 * len(word)
        - 60 * (" " in word) - 80 * word[0].isupper() - 200 * (not word[0].isalpha())
    )


def is_offensive(parts, synsets, wiktionary):
    if wiktionary and wiktionary["offensive"] and 2 * wiktionary["offensive"] >= wiktionary["senses"]:
        return True
    if not parts:
        return False
    first = next(iter(parts.values()))[0]
    return bool(OFFENSIVE_DEFINITION.search(definition(synsets[first["synset"]])))


def form_keys(word, entry, wiktionary):
    forms = {form for part in entry.values() for form in part.get("form", [])}
    if wiktionary:
        forms |= wiktionary["forms"]
    keys = {normalize_key(form) for form in forms if not re.search(r"\s", form) and any(map(str.isalnum, form))}
    return keys - {normalize_key(word)}


# Curated lists

def load_overrides(path):
    with open(path, encoding="utf-8", newline="") as file:
        return {row["word"]: row["offensive"] == "1" for row in csv.DictReader(file)}


def load_grammar(path):
    """Returns word -> part of speech that replaces Simple Wiktionary's "preposition" or "determiner", or ""."""
    with open(path, encoding="utf-8", newline="") as file:
        return {row["word"]: row["part"] for row in csv.DictReader(file)}


def load_photo_deny(path):
    lines = (line.strip() for line in path.read_text(encoding="utf-8").splitlines())
    return {line for line in lines if line and not line.startswith("#")}


def load_visuals(path, headwords):
    if not path.exists():
        return {}
    visuals = {}
    with open(path, encoding="utf-8", newline="") as file:
        rows = csv.DictReader(file)
        for row in rows:
            if row["word"] not in headwords:
                raise BuildError(f"{path.name} line {rows.line_num}: {row['word']!r} is not a headword")
            visuals[row["word"]] = row["asset"]
    return visuals


# Build

SCHEMA = """
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE word(id INTEGER PRIMARY KEY, key TEXT NOT NULL, display TEXT NOT NULL,
                  rank INTEGER NOT NULL, flags INTEGER NOT NULL);
CREATE INDEX word_key ON word(key, rank DESC);
CREATE TABLE form(key TEXT NOT NULL, word_id INTEGER NOT NULL, PRIMARY KEY(key, word_id)) WITHOUT ROWID;
CREATE TABLE block(id INTEGER PRIMARY KEY, body BLOB NOT NULL);
"""


def deflate(entries):
    compressor = zlib.compressobj(9, zlib.DEFLATED, -15)
    text = json.dumps(entries, ensure_ascii=False, separators=(",", ":"))
    return compressor.compress(text.encode()) + compressor.flush()


def describe(path):
    with open(path, "rb") as file:
        return f"{path.name} sha256:{hashlib.file_digest(file, 'sha256').hexdigest()}"


def build(oewn, simple, wiktionary, out, visuals, min_words, max_bytes):
    for path in (oewn, simple, wiktionary):
        if not path.is_file():
            raise BuildError(f"Source file is missing: {path}")

    entries, synsets = load_wordnet(oewn)
    if len(entries) < min_words:
        raise BuildError(f"Only {len(entries)} words, expected at least {min_words}")
    grammar = load_grammar(DATA / "grammar_words.csv")
    simple_words = load_simple(simple, entries.keys() | grammar.keys(), grammar)
    # WordNet has no grammar words, such as "the". They have simple meanings but no full definitions.
    added = [word for word in grammar if word not in entries and simple_words.get(word, {}).get("m")]
    entries.update((word, {}) for word in added)
    drawings = load_visuals(visuals, entries)
    wiktionary_words = load_wiktionary(wiktionary, entries)
    overrides = load_overrides(DATA / "sensitive_overrides.csv")
    photo_deny = load_photo_deny(DATA / "photo_deny.txt")

    parts = {word: merge_parts(entry) for word, entry in entries.items()}
    offensive = {
        word for word in entries
        if overrides.get(word, is_offensive(parts[word], synsets, wiktionary_words.get(word)))
    }
    # Sense IDs are lower case, so the real spelling comes from the entry that owns the sense.
    sense_words = {
        sense["id"]: word for word, groups in parts.items() for senses in groups.values() for sense in senses
    }

    counts = count_words(synsets)

    def rank(word):
        if parts[word]:
            return wordnet_rank(word, parts[word], synsets, word in simple_words)
        return grammar_rank(word, simple_words[word], counts)

    def flags(word):
        if word in offensive:
            return OFFENSIVE
        nouns = parts[word].get("noun")
        photo = nouns and synsets[nouns[0]["synset"]]["topic"] in PHOTO_TOPICS and word not in photo_deny
        return PHOTO if photo else 0

    def entry(word):
        from_simple = simple_words.get(word, {"m": {}, "sounds": []})
        from_wiktionary = wiktionary_words.get(word, {"sounds": [], "origins": [], "examples": {}})
        unflagged = word not in offensive

        def allowed(other):
            return not (unflagged and other in offensive)

        def suitable(texts):
            # "bitchy" has no offensive flag, but its own meanings must be able to name it.
            if not unflagged or PROFANITY.search(word):
                return texts
            return [text for text in texts if not PROFANITY.search(text)]

        simple_parts = {}
        for part, definitions in from_simple["m"].items():
            kept = [compact(t=d["t"], e=suitable(d.get("e", []))) for d in definitions if suitable([d["t"]])]
            if kept:
                simple_parts[part] = kept

        full = []
        for part, senses in parts[word].items():
            built = [build_sense(word, sense, synsets, sense_words, allowed, suitable) for sense in senses]
            extra = []
            if not any("e" in sense for sense in built + simple_parts.get(part, [])):
                extra = [
                    example for example in suitable(unique(from_wiktionary["examples"].get(part, [])))
                    if all(map(allowed, re.findall(r"[\w'-]+", example.lower())))
                ][:2]
            full.append(compact(p=part, s=built, x=extra))
        return compact(
            i=choose_ipa(from_wiktionary["sounds"], from_simple["sounds"], wordnet_sounds(entries[word])),
            m=[{"p": part, "d": definitions} for part, definitions in simple_parts.items()],
            p=full,
            o=from_wiktionary["origins"],
            v=drawings.get(word),
        )

    order = sorted((normalize_key(word), word) for word in entries)
    partial = out.with_name(out.name + ".part")
    partial.unlink(missing_ok=True)
    try:
        database = sqlite3.connect(partial)
        database.executescript(SCHEMA)
        database.executemany("INSERT INTO meta VALUES(?, ?)", [
            ("schema_version", "1"),
            ("built_at", datetime.datetime.now(datetime.UTC).isoformat(timespec="seconds")),
            ("word_count", str(len(order))),
            ("source_oewn", describe(oewn)),
            ("source_simple", describe(simple)),
            ("source_wiktionary", describe(wiktionary)),
        ])
        database.executemany("INSERT INTO word VALUES(?, ?, ?, ?, ?)", (
            (index, key, word, rank(word), flags(word))
            for index, (key, word) in enumerate(order)
        ))
        database.executemany("INSERT INTO form VALUES(?, ?)", (
            (key, index)
            for index, (_, word) in enumerate(order)
            for key in form_keys(word, entries[word], wiktionary_words.get(word))
        ))
        database.executemany("INSERT INTO block VALUES(?, ?)", (
            (start // BLOCK_SIZE, deflate([entry(word) for _, word in order[start:start + BLOCK_SIZE]]))
            for start in range(0, len(order), BLOCK_SIZE)
        ))
        database.commit()
        database.execute("VACUUM")
        check = database.execute("PRAGMA integrity_check").fetchone()[0]
        database.close()
        if check != "ok":
            raise BuildError(f"Integrity check failed: {check}")
        size = partial.stat().st_size
        if size > max_bytes:
            raise BuildError(f"Database is {size} bytes, the limit is {max_bytes}")
        os.replace(partial, out)
    finally:
        partial.unlink(missing_ok=True)
    print(
        f"{len(order)} words, {size / 1e6:.1f} MB, {len(simple_words)} in Simple Wiktionary, "
        f"{len(wiktionary_words)} in Wiktionary, {len(offensive)} offensive, {len(drawings)} drawings"
    )
    print(f"Grammar words ({len(added)} of {len(grammar)}):", "; ".join(added))
    # For review: correct mistakes in sensitive_overrides.csv.
    print("Offensive:", "; ".join(sorted(offensive)))


def main(arguments=None):
    parser = argparse.ArgumentParser(description="Builds the dictionary database.")
    parser.add_argument("--oewn", type=Path, required=True)
    parser.add_argument("--simple", type=Path, required=True)
    parser.add_argument("--wiktionary", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--visuals", type=Path, default=DATA / "visuals.csv")
    parser.add_argument("--min-words", type=int, default=125_000)
    parser.add_argument("--max-bytes", type=int, default=60_000_000)
    options = parser.parse_args(arguments)
    try:
        build(**vars(options))
    except BuildError as error:
        sys.exit(f"error: {error}")


if __name__ == "__main__":
    main()
