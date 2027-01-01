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
