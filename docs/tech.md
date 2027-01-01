# Technical notes

Checked with Blood 0.0.29, Clang 23.1.7 and Arch Linux on 1 January 2027. The toolchain is pinned in
`workspace.blood` and dependencies in `package.lock`.

## Packages and capabilities

| Folder | Package | `caps` | Holds |
|---|---|---|---|
| `core/` | `arteria.core` | none | cents, checks, suites, scorers, results |
| `model/` | `arteria.model` | Fs, Clock | `Model` service; Script, Record and Limit layers |
| `nim/` | `arteria.nim` | Net, Clock, Random, Fs, Scheduler, Process | `Nim` layer |
| `app/` | `arteria` | the above, Env, Stdio | the `arteria` program |
| `offline/` | `arteria.offline` | Fs, Env, Stdio | `compare`, and a placeholder for `regrade` |

- `nim` needs `.Process` because `http` declares it, and a package cannot grant what it lacks.
- `model` has `test_caps: [.Scheduler]` for the virtual-time test.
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
2. `blood check` cannot know that a new function is missing from that test.
   `scripts/check-purity.sh` can: it lists the public functions and fails on a missing one, or on any
   that has `needs`. CI must run it.

`compare` and `regrade` live in `arteria.offline`, which has no `.Net`. They provide `SystemFs`,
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

## Grading rules

| Check | Passes when |
|---|---|
| `Number` | the exact amount appears anywhere in the answer, and every `must_cite` appears as whole words |
| `Contains` | the text appears as whole words, ignoring case and line breaks |
| `Pattern` | the regex matches anywhere; case matters unless it starts with `(?i)` |
| `Abstain` | the answer says it cannot answer, and gives no `$` amount |
| `Rubric` | never, until there is a judge: always `JudgeBroke` |

- An answer that names the right amount and a wrong one still passes `Number`. "Not $14,600 but
  $13,850" passes for 14,600.
  **Decision, 1 January 2027:** this rule stays for now. Revisit it in Phase 3, when there are real answers
  to judge it by.
- Amounts must be exact. `$1.5 million`, `12%`, `-$5` and `p501` are not read as money.
- `Abstain` knows a fixed list of English phrases, in `core/src/score.blood`.
- A case is stable when every run passed. A stable case that turns unstable is a regression, and so
  is one that disappears from the new results.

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
- The limiter's burst must be 1. A larger burst on top of a steady 35 a minute breaks the limit.
- `blood map pkg/http` works only in Blood's own repository. Use `blood map --sig 'http.*'`.
- A variable named like a package hides it: with a parameter called `regex`, `regex.is_match(..)`
  is read as a method on the parameter.
- `std.text.Char` has no `Show`. Append one with `std.text.push_char(mut out, c)`.
- Names are shared across a namespace's files, tests included, so a test helper can clash with a
  private function.
- `regex.Matcher.compile` runs in linear time. `regex.compile_pcre` backtracks and is not used.
- `blood test core --seeds 0:3000` takes about 96 seconds. Use `-k` to run one property at a time.
