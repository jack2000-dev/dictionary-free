#!/bin/bash
# Places the dictionary database at App/Resources/dictionary.sqlite.
# Uses the published release when data/dictionary.sha256 exists, otherwise the test fixture.
set -euo pipefail
cd "$(dirname "$0")/.."

dest=App/Resources/dictionary.sqlite
url=https://github.com/jack2000-dev/dictionary-free/releases/download/data-v1/dictionary.sqlite
mkdir -p App/Resources

if [[ ! -f data/dictionary.sha256 ]]; then
  cp data/fixtures/fixture.sqlite "$dest"
  echo "Using the fixture database"
  exit 0
fi

expected=$(awk '{print $1}' data/dictionary.sha256)
if [[ -f $dest && $(shasum -a 256 "$dest" | awk '{print $1}') == "$expected" ]]; then
  echo "Database already up to date"
  exit 0
fi

curl --fail --location --silent --show-error --retry 5 -o "$dest.part" "$url"
actual=$(shasum -a 256 "$dest.part" | awk '{print $1}')
if [[ $actual != "$expected" ]]; then
  rm -f "$dest.part"
  echo "Hash mismatch: expected $expected, got $actual" >&2
  exit 1
fi
mv "$dest.part" "$dest"
echo "Downloaded the full database"
