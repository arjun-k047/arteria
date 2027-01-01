#!/bin/sh
# Grades the recorded answers in cassettes/tax again, offline. Fails if a case that passes in results/tax no
# longer does, or if results/tax/report.md is out of date. Then counts again what the judge got right on the
# hand-written answers, and fails if that differs from results/judge.txt.
#
# With --accept it replaces those results with the new ones instead. Review that change before committing it.
set -eu
cd "$(dirname "$0")/.."

accept=no
if [ "${1:-}" = --accept ]; then accept=yes; fi

suite=suites/tax.toml
tapes=cassettes/tax
baseline=results/tax
out=build/check-recordings
rm -rf "$out"
mkdir -p "$out"
for program in regrade compare report judgecheck; do
    blood build arteria.offline.$program.main -o build/arteria-$program >/dev/null
done

set --
for judged in "$tapes"/*.judge.jsonl; do
    name=$(basename "$judged" .judge.jsonl)
    build/arteria-regrade --suite $suite --cassette "$tapes/$name.jsonl" --judgements "$judged" \
        --out "$out/$name.json" >"$out/$name.txt"
    set -- "$@" "$name"
done

if [ $accept = yes ]; then
    for name in "$@"; do cp "$out/$name.json" "$baseline/$name.json"; done
fi

failed=0
for name in "$@"; do
    echo "== $name: $(tail -n 1 "$out/$name.txt")"
    build/arteria-compare "$baseline/$name.json" "$out/$name.json" || failed=1
done

files=
for name in "$@"; do files="$files $out/$name.json"; done
# shellcheck disable=SC2086 # the names hold no spaces
build/arteria-report --out "$out/report.md" --baseline "$baseline" $files
if [ $accept = yes ]; then cp "$out/report.md" "$baseline/report.md"; fi

if [ $failed = 1 ]; then
    echo "FAIL: a case that used to pass no longer does"
    exit 1
fi
if ! cmp "$out/report.md" "$baseline/report.md"; then
    echo "FAIL: $baseline is out of date. Run scripts/check-recordings.sh --accept and review the change"
    exit 1
fi

build/arteria-judgecheck --suite $suite --answers suites/judge/planted.toml \
    --judgements cassettes/judge/planted.judge.jsonl >"$out/judge.txt"
if [ $accept = yes ]; then cp "$out/judge.txt" results/judge.txt; fi
cat "$out/judge.txt"
if ! cmp "$out/judge.txt" results/judge.txt; then
    echo "FAIL: the judge's score on the hand-written answers changed"
    exit 1
fi
echo "ok: no regression in the recorded answers"
