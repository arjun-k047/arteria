# Arteria

Arteria asks a language model a set of questions, grades the answers, and tells you whether a change of prompt
or model made things worse. It is written in [Blood](https://blood-lang.org).

Every answer is saved. Grading them again is free, needs no key and cannot reach the network, so CI does it on
every push.

## Results

20 questions on Australian tax and BAS, each asked 3 times, recorded on 1 January 2027.

| Model | Prompt | Answers passed | Cases that passed every time |
|---|---|---|---|
| `thinkingmachines/inkling-2-small` | v1 | 51 of 60 (85%) | 17 of 20 |
| `thinkingmachines/inkling-2-small` | v2 | 49 of 60 (82%) | 16 of 20 |
| `nvidia/nemotron-3.5-lightning-30b-a3b` | v1 | 41 of 60 (68%) | 12 of 20 |
| `nvidia/nemotron-3.5-lightning-30b-a3b` | v2 | 41 of 60 (68%) | 12 of 20 |

v1 is a plain instruction. v2 asks for the source and for an honest "I cannot determine this". It did not help on
this suite. [results/tax/report.md](results/tax/report.md) has every case.

## The page

The saved answers can also be graded in a browser, offline. Each case shows its answers and why they passed or
failed:

![The page, showing the cases Inkling did not pass every time, with three failed answers opened](docs/images/page.png)

Change an expected value or a question, and it shows which cases that affects:

![The page after an expected amount was changed from $75,000 to $70,000, with one case now failing](docs/images/edit.png)

## Limits

- The suite is small and covers one topic. Differences of a few answers mean little.
- The judge is lightly tested. It failed all 24 bad answers written to test it and passed all 12 good ones, but
  those are clear cases. A person marked 20 of its real verdicts blind and agreed on 19. At least one other
  verdict looks too generous.
- The judge is made by NVIDIA, and so is one of the two models it grades.
- The ATO site refuses automated downloads, so most expected values came from a web search limited to ato.gov.au.
  They are for 2026-27 and need checking each July.
- CI grades old answers. It catches a worse grader, suite or set of recordings, not a model that has changed
  since.
- A case counts as passing only when every run passed, so a case that gets worse without ever having passed
  every time is not called a regression. The check still fails, because the report changes.

## How it uses Blood

- **Capabilities:** each package declares what it may touch. The grading programs have no `.Net`, so `blood check`
  refuses any change that gives them the network.
- **Services and layers:** the model is a service. Recording, replay, the rate limit, retries, the call limit and
  the judge are layers stacked on it, and tests swap in scripted answers.
- **Types:** pass rates and run counts cannot go out of range, and every kind of check and verdict must be
  handled.
- **Property tests and virtual time:** graders are tested on generated answers, and minutes of rate limiting and
  retries run in an instant.

## Run it

You need Blood 0.0.29 and Clang 16 or newer.

```sh
blood check && blood test
scripts/check-recordings.sh     # grade the saved answers, compare with results/tax, write the report
```

To ask a model, put `NVIDIA_API_KEY=...` in a file outside this folder. This sends the questions to
`integrate.api.nvidia.com`:

```sh
mkdir -p build cassettes/new
blood build arteria.main -o build/arteria
build/arteria run --suite suites/tax.toml --model MODEL --prompt prompts/v1.txt --judge JUDGE_MODEL \
    --key-file KEY_FILE --cassette cassettes/new/NAME.jsonl --judgements cassettes/new/NAME.judge.jsonl \
    --out build/NAME.json --max-calls 90
```

A stopped run continues when you run the same command again. Git ignores everything in `cassettes/` except
`cassettes/tax/` and `cassettes/judge/`.

To grade the saved answers in a browser, and see what an edit to a question or check would change:

```sh
scripts/build-page.sh           # needs wasm-ld, which a Rust toolchain includes
xdg-open build/arteria.html     # one file, works offline
```

To accept new recordings or a changed grader, run `scripts/check-recordings.sh --accept`, then review the change
to `results/`.

## Layout

| Folder | Holds |
|---|---|
| `core/` | checks, grading and comparison |
| `model/`, `runner/` | the model and judge services, and the code that runs a suite |
| `live/`, `nim/`, `app/` | recording, limits, the NVIDIA client and the `arteria` program |
| `offline/` | `arteria-regrade`, `arteria-compare`, `arteria-report`, `arteria-handcheck`, `arteria-judgecheck`, `arteria-page` |
| `web/` | the page, and the grader as WebAssembly |
| `suites/`, `prompts/` | questions and prompts |
| `cassettes/tax/`, `results/tax/` | recorded answers, and the results CI compares with |
| `suites/judge/`, `cassettes/judge/` | the answers written to test the judge, and its replies |
| `docs/tech.md` | how it works in detail |

## Licence

[MIT](LICENSE)
