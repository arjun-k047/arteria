# Phase 0 report

Blood 0.0.29 is pinned. Every Blood feature the design relies on works, with one limit on `caps`
(below). 25 tests pass, and the real call to NVIDIA was answered.

## Installer

`install.sh` from blood-lang.org was read before it ran. It downloads the release from GitHub over
HTTPS, checks its SHA-256, rejects unsafe archive paths, and installs under `~/.blood`. It uses no
sudo and edits no shell files, so `~/.blood/bin` must be added to `PATH` by hand. Clang 23.1.7 was
already installed.

## Answers (details in docs/tech.md)

| | Question | Answer |
|---|---|---|
| a | `std.Json` on enums with data | Yes |
| b | TOML into structs | Yes, through `toml.encode_json`; suites can be TOML |
| c | `where` on lengths | Numbers fully; `str` can only trap; `Vec` no |
| d | `fails` on a service op | Yes |
| e | Stub for POST | `http.ClientStubCtrl.on_post` |
| f | CLI derive | `@derive(cli.Command)`; reads `--suite` and `--runs` |
| g | Environment variable | `std.sys.Env.var` |
| h | `std.perf.stats` for prompt v2 against v1 | No, it compares durations |

## Proofs

| Feature | Result |
|---|---|
| `Permille.check(1001)` is `.None` | pass |
| Cents print and parse back (property test) | pass, also over 500 seeds |
| `core` cannot open files by itself | refused by `blood check` |
| Script and Record layers, saved to `MemFs` | pass |
| 100 asks, at most 35 in any 60 virtual seconds | pass; a burst of 2 makes it fail |
| Request URL, key header, temperature 0, reply parsed | pass, with the stream cut at 1 to 39 bytes |

Refusal text:

```
[access] rejected service_wiring: cannot provide `std.sys.SystemFs`: package does not declare capability `.Fs` (arteria.core:arteria.core.leak) at core/src/leak.blood:2:74 (expr 0)
```

**The limit:** `caps: []` does not refuse a function that declares `needs { std.sys.Fs }` and lets its
caller supply it. `core/src/purity_tests.blood` closes that gap for the grading functions, and
`regrade` must live in a package without `.Net`.

## HTTPS

Native HTTPS works with `http.Client.Live` and `tls.awslc`. With a made-up key, NVIDIA answered 401,
the same as curl. The curl fallback was not needed.

One call with the real key, to `nvidia/nemotron-3.5-lightning-30b-a3b` asking "Reply with the word ok",
streamed back in 2.9 seconds and printed:

```
200 ok
```

A reply that stays silent for over 60 seconds has not been tried.

## Next: Phase 1

Scorers, aggregate and compare in `arteria.core`, tests first. Graders return `Option` or `Result` so
the purity test can cover them. Plan a separate member without `.Net` for `regrade` and `compare`.

## Commits before this report

```
c83bef2 docs(tech): record Blood names, answers and traps
359a692 fix(nim): drop a failure that never happens
0f55a1b feat(app): add ping command over native HTTPS
ed27394 feat(nim): stream answers from NVIDIA over http.Client
6ef1454 test(core): refuse grading functions that need host access
bcfcd65 feat(model): add Model service with script, record and limit layers
729c73c feat(core): add cents, typed checks and TOML suites
83cdc0b chore(workspace): scaffold members with per-package caps
```

# Phase 1 report

Suites, scorers, totals and `compare` are built. 58 tests pass (39 in `core`), lint is clean, and the
gate is met. No network calls were made.

| Part | Result |
|---|---|
| Suites | TOML; a bad value, misspelled field or repeated id is refused with the case and field |
| Scorers | Number, Contains, Pattern, Abstain; Rubric gives `JudgeBroke` until Phase 3 |
| Totals | pass rate in thousandths; a case is stable when every run passed |
| `arteria-compare OLD NEW` | exits 1 if a case that passed now fails or is gone, 2 if it cannot compare |
| `arteria-regrade` | placeholder, exits 2 |

## Gate

| Check | Result |
|---|---|
| Property tests | pass, also over 3000 seeds each |
| File read planted in `core` | refused by `blood check` |
| Scorer that asks its caller for files | refused by `blood check` |
| New `core` function that asks for files | accepted by `blood check`, refused by `scripts/check-purity.sh` |
| Network planted in `arteria.offline` | refused by `blood check` |
| Purity test | covers all 14 public functions |
| Four deliberately broken versions of the code | each made tests fail |

## Decided

`Number` passes if the right amount appears anywhere, so "not $14,600 but $13,850" passes for 14,600.
This rule stays for now and is revisited in Phase 3, once there are real answers to judge it by.

## Changes for Phase 2

- `regrade` needs the Replay layer. `arteria.model` has `.Clock`, which `arteria.offline` does not, so
  either grant it or put Replay in its own package.
- CI must run `scripts/check-purity.sh` as well as `blood check` and `blood test`.

## Commits before this report

```
40dbda1 docs(tech): describe grading rules and the purity check
32428b7 feat(offline): add compare in a package without network access
9699b21 test(core): cover every public function in the purity check
e83a588 feat(core): total runs and compare results
3dbadb0 feat(core): score numbers, text, patterns and abstentions
4b23904 feat(core): refuse bad suites by case and field
```

# Phase 2 report

Saved answers can now be graded again offline, and the parts of a live run (recording, pacing, retrying,
resuming, running several asks at once) are built and tested. No real network calls were made. 87 tests
pass.

## Built

- **Cassettes:** JSON lines, one answer per case and run, all from one model and one prompt. Unfair ones are
  refused by line number.
- **Layers:** Script, Replay, Cache, Record, Limit and Retry. A run setup is one `provide` line.
- **Runner:** several asks at once (4 in the tests), results in suite order. An ask that fails or times out
  becomes `NoAnswer`: never a pass, and counted apart from wrong answers.
- **`arteria-regrade --suite S --cassette C [--out R]`:** prints a summary and writes a file that
  `arteria-compare` reads.

Replay is in `arteria.model`, not in a package of its own as Phase 1 suggested. Instead, everything that
uses files or the clock moved out to `arteria.live`. Nothing `arteria-regrade` depends on now has any
capability.

## Gate

| Check | Result |
|---|---|
| At most 35 asks in any 60 virtual seconds, over 100 cases | pass, also with 20 repeats added |
| A 429 is repeated after growing, random waits | pass, over 20 seeds |
| A silent model is reported after 60 virtual seconds | pass, and the other cases still finish |
| Record then replay gives the same answers | pass, also through the full stack with stubbed HTTP |
| Regrading twice gives the same bytes | pass, with the built program and committed output |
| Whole suite with networking removed (`unshare -rn`) | 87 passed |
| Network planted in `arteria.offline`, directly or through `http` | both refused |
| File read planted in `model`; files asked for in `runner` | refused by `blood check`; by the script |
| Nine deliberately broken versions | each made tests fail |
| `blood check`, `blood lint`, both scripts | pass |

## Correction

The Blood issue log called a generic call in a layer's `defer` a bug. The effects guide documents that
limit, so only its unclear error is worth reporting. The best new candidate is entry 13.

## For Phase 3

- `arteria run` is not wired yet; the full layer stack it needs is tested in `app/src/stack_tests.blood`.
- Stopping a real connection that has gone silent is untested.
- A dropped connection is not repeated, only 429 and 5xx. A resumed run asks those again.
- If asks fail in a live run, a regrade gives the same pass counts but another reason for them. If no case
  got as far as the last run, regrading sees one run fewer.
- Git ignores `cassettes/`, so the recordings CI needs in Phase 4 must go elsewhere or be allowed.
