import contextlib
import gzip
import io
import json
import sqlite3
import subprocess
import sys
import tempfile
import unittest
import zlib
from pathlib import Path

import build

FIXTURES = build.DATA / "fixtures"


def arguments(out, **changes):
    options = {
        "oewn": FIXTURES / "oewn.zip",
        "simple": FIXTURES / "simple.jsonl.gz",
        "wiktionary": FIXTURES / "wiktionary.jsonl.gz",
        "visuals": FIXTURES / "visuals.csv",
        "min-words": 150,
        "out": out,
    } | changes
    return [str(part) for name, value in options.items() for part in (f"--{name}", value)]


class FieldTests(unittest.TestCase):
    def test_keys_match_the_shared_cases(self):
        for case in json.loads((FIXTURES / "keys.json").read_text(encoding="utf-8")):
            with self.subTest(case["in"]):
                self.assertEqual(build.normalize_key(case["in"]), case["key"])

    def test_origin_keeps_only_the_text_after_the_tree(self):
        tree = "Etymology tree\nMiddle English fre\nEnglish free\n▲\nEnglish free"
        self.assertEqual(build.clean_origin(tree + "\nFrom Middle English fre.", "free"), "From Middle English fre.")
        self.assertEqual(build.clean_origin(tree, "free"), "")
        self.assertEqual(build.clean_origin("Etymology tree\nLatin liber", "free"), "")

    def test_origin_has_no_line_breaks_or_cognate_list(self):
        text = "From Middle English runnen,\nyronne (“to run”).\nCognates\nDutch rennen"
        self.assertEqual(build.clean_origin(text, "run"), "From Middle English runnen, yronne (“to run”).")

    def test_origin_has_no_proto_indo_european_heading(self):
        self.assertEqual(build.clean_origin("PIE word\n *swé\nFrom Latin.", "x"), "From Latin.")
        self.assertEqual(build.clean_origin("From orphan + -hood.\nPIE word *h₃órbʰos", "x"), "From orphan + -hood.")

    def test_stray_markup_is_removed(self):
        for text, expected in {
            "bigger than [[normal].": "bigger than normal.",
            "in [[layman's terms|plain words]].": "in plain words.",
            "a sex position]] where": "a sex position where",
            "the creative] process": "the creative process",
            "{{nautical (US) A fathom": "(US) A fathom",
            "{{transitive} (informal) If": "(informal) If",
            "x needs y. {{ant|independence}": "x needs y.",
            "in full bloom .": "in full bloom.",
            "[with to] I like to listen.": "[with to] I like to listen.",
        }.items():
            with self.subTest(text):
                self.assertEqual(build.strip_markup(text), expected)

    def test_placeholders_are_dropped_or_completed(self):
        self.assertEqual(build.simple_gloss(": This short section needs someone to add to it.", "ill"), "")
        self.assertEqual(build.simple_gloss(":Template:third persons singular of", "fatigues"), "")
        self.assertEqual(
            build.simple_gloss(":Template:unsure of", "shan't"), "The negative form of shall; shall not."
        )

    def test_sometimes_offensive_is_not_offensive(self):
        self.assertTrue(build.is_offensive_sense(["offensive"]))
        self.assertFalse(build.is_offensive_sense(["offensive", "sometimes"]))
        self.assertFalse(build.is_offensive_sense(["offensive", "possibly"]))
        self.assertTrue(build.is_offensive_sense(["offensive", "sometimes", "vulgar"]))

    def test_profanity_matches_crude_words_only(self):
        for text in ("fuckin' bitch", "To fist-fuck.", "Bullshit!", "two whores"):
            self.assertTrue(build.PROFANITY.search(text), text)
        for text in ("He mishit the ball.", "Scunthorpe", "shiitake", "a niggardly sum", "a cocktail", "pussycat"):
            self.assertFalse(build.PROFANITY.search(text), text)

    def test_long_origin_ends_at_a_sentence(self):
        sentence = "From Latin, cf. Greek, by J. Smith."
        text = sentence + " Then, e.g. " + "word " * 200
        self.assertEqual(build.clean_origin(text, "x"), sentence)
        unbroken = build.clean_origin("word " * 200, "x")
        self.assertLessEqual(len(unbroken), 601)
        self.assertTrue(unbroken.endswith("word…"))

    def test_ipa_prefers_labelled_then_untagged_then_the_next_source(self):
        plain = {"ipa": "/plain/"}
        us = {"ipa": "/us/", "tags": ["General-American"]}
        uk = {"ipa": "/uk/", "tags": ["Received-Pronunciation"]}
        other = {"ipa": "/au/", "tags": ["Australia"]}
        narrow = {"ipa": "[us]", "tags": ["US"]}
        self.assertEqual(
            build.choose_ipa([plain, narrow, uk, us]), [{"l": "US", "t": "/us/"}, {"l": "UK", "t": "/uk/"}]
        )
        self.assertEqual(build.choose_ipa([other, narrow, plain], [us]), [{"t": "/plain/"}])
        self.assertEqual(build.choose_ipa([other], [uk]), [{"l": "UK", "t": "/uk/"}])

    def test_offensive_needs_half_of_the_senses(self):
        synsets = {"1": {"definition": ["a word"]}, "2": {"definition": ["an ethnic slur"]}}
        plain, slur = {"noun": [{"synset": "1"}]}, {"noun": [{"synset": "2"}]}
        self.assertTrue(build.is_offensive(plain, synsets, {"senses": 4, "offensive": 2}))
        self.assertFalse(build.is_offensive(plain, synsets, {"senses": 5, "offensive": 2}))
        self.assertFalse(build.is_offensive(plain, synsets, None))
        self.assertTrue(build.is_offensive(slur, synsets, None))


class DatabaseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.directory.cleanup)
        cls.out = Path(cls.directory.name) / "test.sqlite"
        with contextlib.redirect_stdout(io.StringIO()):
            build.main(arguments(cls.out))
        cls.database = sqlite3.connect(cls.out)
        cls.addClassCleanup(cls.database.close)
        cls.words = cls.database.execute("SELECT id, key, display, flags FROM word ORDER BY id").fetchall()
        cls.entries = [
            entry
            for (body,) in cls.database.execute("SELECT body FROM block ORDER BY id")
            for entry in json.loads(zlib.decompress(body, -15))
        ]
        cls.ids = {display: index for index, _, display, _ in cls.words}

    def flags(self, word):
        return self.words[self.ids[word]][3]

    def test_ids_are_contiguous_and_follow_key_order(self):
        self.assertEqual([row[0] for row in self.words], list(range(len(self.entries))))
        order = [(key, display) for _, key, display, _ in self.words]
        self.assertEqual(order, sorted(order))

    def test_entry_belongs_to_its_word(self):
        entry = self.entries[self.ids["lucid"]]
        self.assertEqual(entry["m"][0]["d"][0]["t"], "If something is lucid, it is clear and can be understood easily.")
        self.assertIn("limpid", entry["p"][0]["s"][0]["s"])
        self.assertTrue(entry["i"] and entry["o"])
        self.assertEqual(self.entries[self.ids["bridge"]]["v"], "emoji_1f309")

    def test_stubs_and_quotations_are_left_out(self):
        with gzip.open(FIXTURES / "simple.jsonl.gz", "rt", encoding="utf-8") as file:
            self.assertIn("needs someone to add", file.read())
        with gzip.open(FIXTURES / "wiktionary.jsonl.gz", "rt", encoding="utf-8") as file:
            self.assertIn("QUOTATION TEXT REMOVED", file.read())
        stored = json.dumps(self.entries)
        self.assertNotIn("needs someone to add", stored)
        self.assertNotIn("QUOTATION TEXT REMOVED", stored)
        self.assertTrue(any("x" in part for entry in self.entries for part in entry.get("p", [])))

    def test_grammar_words(self):
        for word, part in {
            "the": "determiner", "and": "conjunction", "because": "conjunction", "with": "preposition",
            "she": "pronoun", "everyone": "pronoun", "should": "verb", "isn't": "verb", "it's": "contraction",
        }.items():
            with self.subTest(word):
                entry = self.entries[self.ids[word]]
                self.assertEqual(entry["m"][0]["p"], part)
                self.assertNotIn("p", entry)
                self.assertTrue(entry["i"])
        first = self.database.execute("SELECT display FROM word WHERE key GLOB 'the*' ORDER BY rank DESC").fetchone()
        self.assertEqual(first, ("the",))

    def test_crude_text_is_not_shown_under_other_words(self):
        for _, _, display, flags in self.words:
            if flags & build.OFFENSIVE or build.PROFANITY.search(display):
                continue
            entry = self.entries[self.ids[display]]
            texts = [text for group in entry.get("m", []) for d in group["d"] for text in [d["t"], *d.get("e", [])]]
            for part in entry.get("p", []):
                texts += part.get("x", []) + [text for sense in part["s"] for text in sense.get("e", [])]
            for text in texts:
                self.assertFalse(build.PROFANITY.search(text), (display, text))

    def test_offensive_flags(self):
        for word, expected in {"fuck": 1, "bitch": 1, "holy shit": 1, "cock": 0, "queer": 0, "free": 0}.items():
            with self.subTest(word):
                self.assertEqual(self.flags(word) & build.OFFENSIVE, expected)

    def test_offensive_words_are_not_listed_under_other_words(self):
        offensive = {display for _, _, display, flags in self.words if flags & build.OFFENSIVE}
        for _, _, display, flags in self.words:
            if flags & build.OFFENSIVE:
                continue
            for part in self.entries[self.ids[display]].get("p", []):
                for sense in part["s"]:
                    listed = {word for field in "sar" for word in sense.get(field, [])}
                    self.assertFalse(listed & offensive, display)

    def test_photo_flags(self):
        self.assertTrue(self.flags("bridge") & build.PHOTO)
        for word in ("serendipity", "cock", "dildo", "fuck"):
            self.assertFalse(self.flags(word) & build.PHOTO, word)

    def test_forms(self):
        def words(form):
            rows = self.database.execute(
                "SELECT display FROM form JOIN word ON id = word_id WHERE form.key = ?", (form,)
            )
            return {display for (display,) in rows}

        self.assertIn("run", words("ran"))
        self.assertIn("mouse", words("mice"))
        self.assertIn("good", words("better"))
        self.assertNotIn("run", words("run"))


class FailureTests(unittest.TestCase):
    def assert_fails(self, message, **changes):
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory) / "test.sqlite"
            result = subprocess.run(
                [sys.executable, build.__file__, *arguments(out, **changes)], capture_output=True, text=True
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(message, result.stderr)
            self.assertEqual(list(Path(directory).iterdir()), [])

    def test_missing_source(self):
        self.assert_fails("Source file is missing", wiktionary="/nonexistent.gz")

    def test_too_few_words(self):
        self.assert_fails("expected at least 125000", **{"min-words": 125000})

    def test_too_large(self):
        self.assert_fails("the limit is 1000", **{"max-bytes": 1000})

    def test_drawing_for_an_unknown_word(self):
        with tempfile.NamedTemporaryFile("w", suffix=".csv") as file:
            file.write("word,asset\nbridge,emoji_1f309\nnotaword,emoji_1\n")
            file.flush()
            self.assert_fails("line 3: 'notaword' is not a headword", visuals=file.name)


if __name__ == "__main__":
    unittest.main()
