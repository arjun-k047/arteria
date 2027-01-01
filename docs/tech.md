# Technical notes

Checked with Blood 0.0.29, Clang 23.1.7 and Arch Linux on 1 January 2027. The toolchain is pinned in
`workspace.blood` and dependencies in `package.lock`.

## Packages and capabilities

| Folder | Package | `caps` | Holds |
|---|---|---|---|
| `core/` | `arteria.core` | none | cents, checks, suites, scorers, reading a judge's reply, results |
| `model/` | `arteria.model` | none | `Model` and `Judge` services, cassettes; Script, Replay, Cache and Judge.By layers |
| `runner/` | `arteria.runner` | none | `run_suite`, `try_judge`, `regrade` |
| `live/` | `arteria.live` | Fs, Clock | Record, Limit, Retry and Budget layers |
| `nim/` | `arteria.nim` | Net, Clock, Random, Fs, Scheduler, Process | `Nim` layer |
| `app/` | `arteria` | the above, Env, Stdio | the `arteria` program |
| `offline/` | `arteria.offline` | Fs, Env, Stdio | the `arteria-regrade`, `arteria-compare`, `arteria-report`, `arteria-handcheck`, `arteria-judgecheck` and `arteria-page` programs |
| `web/` | `arteria.web` | none | `grade`, the function the page calls, and `page.html` |

- `offline` depends only on `core`, `model` and `runner`, and none of those has any capability. Replay
  takes a cassette that is already parsed, so it needs no files; the program reads them.
- Regrading is a separate program, `arteria-regrade`, because the `arteria` program has `.Net`.
- `regrade` runs under `std.tasks.Tasks.Deterministic`, which needs no capability and answers in order.
- `nim` needs `.Process` because `http` declares it, and a package cannot grant what it lacks.
- `live` and `runner` have `test_caps: [.Scheduler]` for the virtual-time tests.
- The `Grant`s in `workspace.blood` are for what `http` itself depends on.
- `tls.awslc` is C code (`allow_ffi: true`). It links a prebuilt AWS-LC archive that its package
  pins by SHA-256 and fetches from `https://anoma.ly`.

## What an empty `caps` does and does not stop

A planted function in `core` that provides the real filesystem is refused by `blood check`:

```
[access] rejected service_wiring: cannot provide `std.sys.SystemFs`: package does not declare capability `.Fs` (arteria.core:arteria.core.leak) at core/src/leak.blood:2:74 (expr 0)
  hint: add the missing capability to `caps: [...]` in `package.blood`, or provide only the needed layers
```

A `main` in `core` that needs files is refused with the same rule:

```
[check] rejected service_wiring: cannot provide `std.sys.Fs`: package does not declare capability `.Fs` (arteria.core.main) at core/src/leak.blood:2:79 (expr 0)
```

A function that declares `needs { std.sys.Fs }` and leaves its caller to provide it is **accepted**.
Two things cover that case:

1. `core/src/purity_tests.blood` stores every public function of `core` as a plain `fn` value. Those
   cannot carry services, so adding `needs` to one is refused by `blood check` with
   `second_class_closure`. A stored `fn` cannot declare `fails` either, so these functions return
   `Option` or `Result`. One with a `requires` rule is wrapped: `{ a, b => pass_rate(a, b) }`.
   `model/src/purity_tests.blood` does the same for `model`.
2. `blood check` cannot know that a new function is missing from that test.
   `scripts/check-purity.sh` can: it lists the public functions and fails on a missing one, or on any
   that has `needs`. CI runs it.

The programs that grade live in `arteria.offline`, which has no `.Net`. They provide `SystemFs`,
`SystemEnv` and `SystemStdio` one by one, because `std.sys.Host` includes the network.

## Answers

**a. Does `@derive(std.Json)` handle enums with data fields?** Yes. `Check.Number` becomes
`{"Number":{"expected_cents":1460000,"must_cite":["p501"]}}` and reads back. Tested in `core`.

**b. Does `toml` decode into structs?** Not directly: `toml.parse` gives a `toml.Value`.
`toml.encode_json(value, false)` with `std.json.decode<Suite>` works, but ignores unknown fields and
cannot say which case is wrong. `core/src/suite.blood` reads the `toml.Value` itself, so an error names
the case and field.

**c. Does a refinement `where` work on lengths?** Fully on numbers only.

| Base | `T.check(x)` gives an `Option` | `T(x)` traps on a bad value |
|---|---|---|
| numbers | yes | yes |
| `str` | no: `unsupported_type` | yes |
| `Vec` | no: `unsupported_type` | no usable constructor found |

Check lengths with ordinary code when a suite loads.

**d. Can a service op declare `fails`?** Yes: `fn ask(q: Ask) -> Answer fails { ModelError }`. Tested
in `model`.

**e. What is the stub's POST helper?** `http.ClientStubCtrl.on_post(path, status, body)`. The path has
no host. `requests()` returns what was sent and `open_body_count()` shows unclosed replies.

**f. What is the CLI derive?** `@derive(cli.Command)` with `cli.parse<T>(args)`. A struct becomes flags
(`key_file` is `--key-file`) and an enum becomes subcommands. `cli.report(usage)` prints the error and
gives the exit code. `--suite` and `--runs` are tested in `app`.

**g. What reads an environment variable?** `std.sys.Env.var(name) -> Option<str>`. Tests use
`std.sys.Env.Test`. A flag can also fall back to one with `@cli.Command(env: "NAME")`.

**h. Can `std.perf.stats` compare two prompts?** No. It compares durations, where lower is better and
zero is invalid. Pass or fail results give `Inconclusive` with `InvalidSamples`, and a higher pass rate
reads as `Slower`. Use a paired test on the cases whose result changed.

## Layers

The last layer in a `provide` is asked first. A live run is:

```
provide {
    Bearer(key), Nim, Budget(max_calls), Record(answers, judgements), Limit(35), Retry(seed),
    Model.Cache(answers, judgements), Judge.By(judge_model),
} { run_suite(suite, setup) }
```

- `Budget` counts every call that reaches the provider, repeats and judging included, and refuses the rest.
- `Record` sits next to the model, so its latency leaves out waiting and repeats.
- `Retry` comes after `Limit`, so repeats count towards the limit. The other way round, a test measured
  47 asks in a minute instead of 35.
- `Cache` is last, so an answer already saved costs no wait and is not saved again. It lets a stopped run
  continue, using the cassette that run wrote.
- `Judge.By` asks through the same layers, so the judge shares the limit, repeats, recording and replay.
- `Retry` repeats 429, 5xx and lost connections, up to 5 times, after about 1, 2, 4, 8 and 16 seconds, each shortened
  by up to half at random.
- The time limit for one ask is in the runner and covers waiting and repeats.

## Cassettes

JSON lines, one answer per case and run: `case_id`, `run`, `model`, `prompt_id`, `question`, `latency_ms`,
`text`.

- The judge's replies go to a second cassette. Its `question` holds the question, rubric and answer that
  were judged, so a changed answer or rubric is not graded by an old reply.
- One cassette holds one model and one prompt. Mixed, repeated or unreadable lines are refused by line
  number. This includes a last line cut short by a crash: delete it and continue.
- Answers match by case and run, so a case that wavers between runs still does when replayed.
- The question is saved too. If a suite's wording changes, the old answer is not graded.
- `prompt_id(name, instructions)` adds a hash of the text, so an edited prompt gets a new name.
- A failed ask is not saved. When regraded it is unanswered again, with a different reason.
- The number of runs is the highest one in the cassette.
- Test cassettes are in `tests/fixtures/`. Git ignores `cassettes/`, except `cassettes/tax/` and
  `cassettes/judge/`.

## Verdicts without an answer

`Verdict.NoAnswer` marks an ask that timed out, failed or has no saved answer. It is never a pass, and
the summary counts it apart from wrong answers.

## Checks

- `scripts/check-purity.sh`: `core` and `model` functions need nothing, `runner` only the model, judge and tasks.
- `scripts/check-regrade.sh`: builds the offline programs and compares two regrades with the committed
  output.
- `scripts/check-recordings.sh`: grades `cassettes/tax/`, compares each run with `results/tax/` and writes the
  report. It fails when a case that passed every run no longer does, and when `results/tax/report.md` is not
  what the recordings give, which also catches a removed recording. It then counts the judge's verdicts on the hand-written answers and compares them with
  `results/judge.txt`. `--accept` replaces both.
- `scripts/check-page.mjs`: grades every recording with the WebAssembly inside `build/arteria.html` and fails unless
  the verdicts and summaries equal the ones above, byte for byte. Run `check-recordings.sh` and `build-page.sh`
  first. It needs Node.

## CI

`.github/workflows/check.yml` runs `blood check`, `blood test` and the scripts above on every push.

- It has read access to the repository and no secrets. The programs that grade cannot reach the network.
- The Blood archive is pinned by version and SHA-256, and each action by commit. When `toolchain` in
  `workspace.blood` changes, change both values in the workflow.
- `~/.blood` and `~/.cache/blood` are cached until the toolchain or `package.lock` changes.
- The report is shown on the run's summary page.

## Grading rules

| Check | Passes when |
|---|---|
| `Number` | the exact amount appears anywhere in the answer, every `must_cite` appears as whole words, and the writer does not decline |
| `Contains` | the text appears as whole words, ignoring case and line breaks |
| `Pattern` | the regex matches anywhere; case matters unless it starts with `(?i)` |
| `Abstain` | the answer says it cannot answer, and gives no `$` amount |
| `Rubric` | every `must_cite` appears, and the judge replies `PASS` with a reason |

- The judge must start with `PASS` or `FAIL` in capitals, then a colon or line break and a reason. No reason,
  both words, Markdown or text before the verdict makes it `JudgeBroke`. So does no reply. Neither is a pass.
- Until 1 January 2027 the judge was asked for `{"pass": true, "reason": "..."}`, and left out a quote in 9 of 72
  replies. With `PASS` or `FAIL`, none of 72 was unreadable. A reply in valid JSON is still read, so older cassettes get the same grades.
- `arteria-regrade` uses `Judge.Recorded`, which takes the judge's model and prompt from the cassette.
  `arteria run` refuses to continue a judge cassette made with other instructions: give it a new file.
- An answer that names the right amount and a wrong one still passes `Number`. "Not $14,600 but
  $13,850" passes for 14,600.
- **Decision, 1 January 2027:** `Number` fails an answer that declines, even with the right amount in it.
  Only first-person wording counts, such as "I cannot determine" or "I'm not sure". Advice like "if you are
  not sure, ask the ATO" does not. "It cannot be determined" is not caught.
- Amounts must be exact. `$1.5 million`, `12%`, `-$5` and `p501` are not read as money.
- `Abstain` also fails an answer that declines and then shows a worked example in dollars. Where that is a good
  answer, use a `Rubric`, as `suites/tax.toml` does.
- `Abstain` knows a fixed list of English phrases, in `core/src/score.blood`.
- A case is stable when every run passed. A stable case that turns unstable is a regression, and so
  is one that disappears from the new results.

## Testing the judge

`suites/judge/planted.toml` holds 36 answers to the 6 rubric cases, each marked good or bad. `arteria judge` shows
them to a judge and saves its replies. `arteria-judgecheck` counts the saved replies again, offline. The judge's
prompt is part of each saved reply, so changing it means asking again: 36 calls.

## The page

`scripts/build-page.sh` writes `build/arteria.html`, one file with the grader, the suite and the recordings in it.

- The grader is `arteria.web.grade`, built for `wasm32-unknown-unknown`. It calls the same `arteria.runner.regrade`
  as `arteria-regrade`, and the module imports nothing.
- `grade` takes three UTF-8 inputs and a buffer, and returns the length of its JSON reply. If the buffer is too small
  it writes nothing, and the page calls again with more room.
- The page's content policy blocks every request. Only the source links leave it, when clicked.
- Editing a question or rubric makes the saved answer or judge reply out of date, so that case shows no answer or
  no judgement instead of an old grade. Editing an expected value regrades fully.
- `#nemotron-v1` at the end of the address opens that recording.
- Blood needs `wasm-ld`. The script looks at `BLOOD_WASM_LD`, then `PATH`, then the Rust toolchain.
- A package that exports a C symbol must list it: `ffi: Ffi { symbols: ["grade"] }`.

## Running

`arteria run` takes one model and one prompt. It exits 0 when every ask was answered and graded, 1 when
some were not and 2 when nothing could be asked. Use new cassettes for
each model and prompt.

Running it again asks only what has no saved answer. A judge's reply that was saved but could not be read
is kept, so that result stays at 1. Each run has its own `--max-calls`, so lower it when continuing. The 35 a
minute limit is also per run: do not run two at once.

Rebuild `arteria` after changing a grading rule, or its scores will not match `arteria-regrade`:
`blood build arteria.main -o build/arteria`. The saved answers are not affected.

To see how many calls a run would still make, give it `--max-calls 0` on copies of the cassettes.

`arteria-handcheck` picks judged answers at random and writes a page to mark by hand. The page holds no
verdict or model name. Given the marks, it prints how often the person and the judge agree.

`suites/tax.toml` holds values from ato.gov.au. That site refuses automated downloads with a 403, so they
were read through a web search limited to it, and need a check by a person.

## Names used

- Tape: `t.pick(n)`, `t.pick_any()` in `test "..." (seed: u64, mut t: std.Tape)`
- Limiter: `ratelimit.Limiter.reserve(now_ns, max_wait_ns)`, `ratelimit.Rate.per_minute(n)`
- Virtual time: `std.tasks.Tasks.Deterministic`, `std.tasks.SimClock`, `blood test --engine vm`
- Streaming: `http.Client.open`, `http.Client.read_body`, `reply.close_quiet()`,
  `http.SseParser.step(chunk, mut at)`, `http.ClientTimeout.streaming()`
- Live client: `std.sys.Host, std.tasks.PoolTasks, http.DnsLookup, http.Client.Live, tls.awslc.Sys,
  tls.awslc.Live`

## Traps met

- A layer's `let` needs a written type, and its call arguments cannot be nested calls: use a helper.
- A layer's `defer` must call a non-generic function. Otherwise the error is only `layer_step`.
- `type X = Y` without `where` is not an alias.
- `while true` has type `()`. Use `loop` when the body returns a value.
- `--engine vm` refuses tests that use `MemFs`, so run only the virtual-time test there.
- `with_timeout` stops a wait in `std.tasks.sleep`, and per the guide one on the network (not tested yet),
  but not one in `std.sys.Clock.sleep`. It returns only when the work has stopped. `Limit` and `Retry`
  use the clock, so a timeout can arrive late by one of their waits.
- `with_timeout` giving a `str` is refused inside a layer. It works in a function the layer calls.
- `match move` with a nested pattern such as `.Err(.NoAnswer { .. })` gives `view_escapes`.
- The limiter's burst must be 1. A larger burst on top of a steady 35 a minute breaks the limit.
- `blood map pkg/http` works only in Blood's own repository. Use `blood map --sig 'http.*'`.
- A variable named like a package hides it: with a parameter called `regex`, `regex.is_match(..)`
  is read as a method on the parameter.
- `std.text.Char` has no `Show`. Append one with `std.text.push_char(mut out, c)`.
- Names are shared across a namespace's files, tests included, so a test helper can clash with a
  private function.
- `regex.Matcher.compile` runs in linear time. `regex.compile_pcre` backtracks and is not used.
- `blood test core --seeds 0:3000` takes about 96 seconds. Use `-k` to run one property at a time.
