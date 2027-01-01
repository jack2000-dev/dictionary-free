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

## WordNet licence notice

This notice from Open English WordNet must appear on every copy of the database.

> This software and database is being provided to you, the LICENSEE, by the Open English Wordnet team under the Creative Commons Attribution 4.0 International License (CC-BY 4.0).
>
> Open English Wordnet 2026 Copyright 2026 by the Open English Wordnet team.
>
> Permission to use, copy, modify and distribute this software and database and its documentation for any purpose and without fee or royalty is hereby granted, provided that you agree to comply with the following copyright notice and statements, including the disclaimer, and that the same appear on ALL copies of the software, database and documentation, including modifications that you make for internal use or for distribution.
>
> WordNet 3.1 Copyright 2011 by Princeton University. All rights reserved.
>
> THIS SOFTWARE AND DATABASE IS PROVIDED "AS IS" AND PRINCETON UNIVERSITY MAKES NO REPRESENTATIONS OR WARRANTIES, EXPRESS OR IMPLIED. BY WAY OF EXAMPLE, BUT NOT LIMITATION, PRINCETON UNIVERSITY MAKES NO REPRESENTATIONS OR WARRANTIES OF MERCHANTABILITY OR FITNESS FOR ANY PARTICULAR PURPOSE OR THAT THE USE OF THE LICENSED SOFTWARE, DATABASE OR DOCUMENTATION WILL NOT INFRINGE ANY THIRD PARTY PATENTS, COPYRIGHTS, TRADEMARKS OR OTHER RIGHTS.
>
> The name of Princeton University or Princeton may not be used in advertising or publicity pertaining to distribution of the software and/or database. Title to copyright in this software, database and any associated documentation shall at all times remain with Princeton University and LICENSEE agrees to preserve same.

## Drawings

The drawings in `App/Assets.xcassets/Visuals/` are from [Fluent Emoji](https://github.com/microsoft/fluentui-emoji), copyright (c) Microsoft Corporation, under the MIT License:

> MIT License
>
> Copyright (c) Microsoft Corporation.
>
> Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE

## Photos

Photos are not part of the app or the database. They load from Wikipedia on request, and each one is shown with its author and licence.
