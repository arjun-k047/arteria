#!/bin/sh
# Builds build/arteria.html: the grader, the tax suite and the saved answers in one file that opens offline.
#
# It needs wasm-ld. Set BLOOD_WASM_LD to its path, or have it on PATH or in a Rust toolchain.
set -eu
cd "$(dirname "$0")/.."

if [ -z "${BLOOD_WASM_LD:-}" ]; then
    BLOOD_WASM_LD=$(command -v wasm-ld || true)
    if [ -z "$BLOOD_WASM_LD" ] && command -v rustc >/dev/null; then
        BLOOD_WASM_LD=$(find "$(rustc --print sysroot)/lib/rustlib" -path '*/gcc-ld/wasm-ld' | head -n 1)
    fi
    if [ -z "$BLOOD_WASM_LD" ]; then
        echo "build-page: wasm-ld not found, set BLOOD_WASM_LD to its path" >&2
        exit 2
    fi
    export BLOOD_WASM_LD
fi

mkdir -p build
blood build arteria.web.grade --target wasm32-unknown-unknown --emit cdylib -o build/web.wasm >/dev/null
blood build arteria.offline.page.main -o build/arteria-page >/dev/null

set --
for judged in cassettes/tax/*.judge.jsonl; do set -- "$@" "${judged%.judge.jsonl}.jsonl"; done
build/arteria-page --template web/page.html --wasm build/web.wasm --suite suites/tax.toml --out build/arteria.html "$@"
echo "ok: build/arteria.html"
