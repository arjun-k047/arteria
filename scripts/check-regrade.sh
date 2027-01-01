#!/bin/sh
# Builds arteria-regrade and arteria-compare, grades the fixture cassette twice and fails unless both
# passes match the committed output byte for byte.
set -eu
cd "$(dirname "$0")/.."

fixtures=tests/fixtures
out=build/check-regrade
mkdir -p "$out"
blood build arteria.offline.regrade.main -o build/arteria-regrade >/dev/null
blood build arteria.offline.compare.main -o build/arteria-compare >/dev/null

for pass in 1 2; do
    build/arteria-regrade --suite $fixtures/tax.toml --cassette $fixtures/tax.jsonl \
        --out "$out/results.$pass.json" >"$out/summary.$pass.txt"
    cmp "$out/summary.$pass.txt" $fixtures/tax.summary.txt
    cmp "$out/results.$pass.json" $fixtures/tax.results.json
done
build/arteria-compare $fixtures/tax.results.json "$out/results.2.json"
echo "ok: regrade is repeatable"
