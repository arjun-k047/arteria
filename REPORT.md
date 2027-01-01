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

# Phase 3 report

`arteria run` works end to end. On 1 January 2027 it ran 20 Australian tax cases, 3 times each, on two
models with two prompts. Regrading the saved answers offline gives the same results as the live run.

## The run

- 276 answers saved (240 from the models, 36 from the judge), under a hard limit of 300 calls.
- Every question was answered. It took about 16 minutes.
- All calls went to `https://integrate.api.nvidia.com/v1/chat/completions`.
- Judge: `nvidia/nemotron-3.5-super-vl-120b-a12b`. Two of its 36 replies were malformed JSON, so they count
  as `JudgeBroke`, not as passes.

## Results

These are the scores as first graded. Two grading changes followed; the final scores are under "Judge reply
format" below.

| | Nemotron, v1 | Nemotron, v2 | Inkling, v1 | Inkling, v2 |
|---|---|---|---|---|
| Facts (42) | 25 | 26 | 33 | 31 |
| Abstain (9) | 3 | 9 | 2 | 9 |
| Judge-graded (9) | 7, and 2 unreadable | 6 | 9 | 9 |
| All (60) | 35 (58%) | 41 (68%) | 44 (73%) | 49 (82%) |
| Cases that passed every time (20) | 9 | 12 | 14 | 16 |

Nemotron is `nvidia/nemotron-3.5-lightning-30b-a3b` and Inkling is `thinkingmachines/inkling-2-small`. v1 is a
plain instruction. v2 asks for the figure with its source, and to say so when unsure.

| v1 to v2 | Fixed | Regressed |
|---|---|---|
| Nemotron | bas-q2-due, no-abn-rate, my-refund, my-bas, my-structure | tax-free-threshold, bas-weekend |
| Inkling | my-refund, my-bas, my-structure | no-abn-label |

## What the numbers mean

- **v2 is not shown to be better on facts.** Nearly all of its gain is in the three abstain cases.
- **That gain is partly the grading rule.** All 13 failed abstain answers under v1 began by declining, then
  explained further. Twelve failed for including a dollar amount, often in a worked example, and one for
  wording that is not on the phrase list.
- **v2 can make a model too careful.** The fact cases that regressed both include answers that said "I cannot determine this"
  to a question the same model had answered correctly.
- **Three cases separate nothing.** Payday Super timing, the super contribution base and the cents per
  kilometre rate failed in all 36 answers. These figures are recent, so the models may not know them.
- **The sample is small:** one topic, 20 cases, and repeats of a case are not independent.

## Number rule, changed after the run

46 of 47 passes under `Number` stated the right amount as the answer. One did not: it said "I cannot
determine the tax-free threshold for the 2026-27 income year", then gave the 2024-25 figure, which is the
same. `Number` now fails an answer that declines. The tables above use the rule as it was during the run.

Regrading the saved answers under the new rule, with no new calls:

| All 60 answers | Nemotron, v1 | Nemotron, v2 | Inkling, v1 | Inkling, v2 |
|---|---|---|---|---|
| Old rule | 35 (58%) | 41 (68%) | 44 (73%) | 49 (82%) |
| New rule | 35 (58%) | 40 (67%) | 44 (73%) | 49 (82%) |

Only that one answer changed. Nemotron now gets 25 of 42 facts with either prompt. The cases that passed
every time, fixed and regressed are the same as before.

## Decline cases, now graded by the judge

The three cases that should be declined moved from `Abstain` to a rubric, so that an answer may decline and
still show a worked example. The judge graded the 36 saved answers: 36 new replies saved, under a limit of 44
calls. No model was asked again.

Seven of the 36 replies are malformed JSON: the quote before the reason is missing. They stay `JudgeBroke` and
do not count as passes. Each one plainly says `"pass": true`, so the last two rows show what the scores would
be if they were read that way.

| | Nemotron, v1 | Nemotron, v2 | Inkling, v1 | Inkling, v2 |
|---|---|---|---|---|
| Declines (9), old rule | 3 | 9 | 2 | 9 |
| Declines (9), judge | 5, and 4 unreadable | 8, and 1 unreadable | 7, and 2 unreadable | 9 |
| All (60), before | 35 (58%) | 40 (67%) | 44 (73%) | 49 (82%) |
| **All (60), judge** | **37 (62%)** | **39 (65%)** | **49 (82%)** | **49 (82%)** |
| Cases that passed every time (20) | 9 | 11 | 15 | 16 |
| Declines (9), malformed replies read | 9 | 9 | 9 | 9 |
| All (60), malformed replies read | 41 (68%) | 40 (67%) | 51 (85%) | 49 (82%) |

- **v2's gain does not hold up.** The judge failed none of the 36 answers. What is left of v2's lead comes from
  replies it could not be read on, and disappears when those are read as written.
- **Inkling is still ahead of Nemotron** with both prompts.
- **The judge is too unreliable in form.** 9 of its 72 replies so far are malformed. It is now
  asked for a simpler one; see below.
- The judge has not been shown a bad answer to these three cases, so this does not prove it would catch one.

The recordings with these judgements are in `cassettes/phase3/rule3/`. The ones beside that folder were judged
before the change and have no verdicts for these cases.

## Judge reply format, changed after the run

The judge is now asked to start with PASS or FAIL, then give one short reason, instead of writing JSON. Anything
unclear is still `JudgeBroke` and never a pass.

The judge then graded all 72 saved answers to the 6 judge-graded cases again: 72 new replies saved, under a limit
of 80 calls. No model was asked again. **These are the final Phase 3 scores.**

| | Nemotron, v1 | Nemotron, v2 | Inkling, v1 | Inkling, v2 |
|---|---|---|---|---|
| Unreadable replies (18), JSON | 6 | 1 | 2 | 0 |
| Unreadable replies (18), PASS or FAIL | 0 | 0 | 0 | 0 |
| All (60), JSON | 37 (62%) | 39 (65%) | 49 (82%) | 49 (82%) |
| **All (60), PASS or FAIL** | **41 (68%)** | **41 (68%)** | **51 (85%)** | **49 (82%)** |
| Cases that passed every time (20) | 12 | 12 | 17 | 16 |

- **v2 is no better than v1** on this suite: the same for Nemotron, two answers lower for Inkling.
- **Inkling is ahead of Nemotron** with both prompts.
- **The new format works:** no unreadable replies, down from 9.
- **One verdict changed** among the 63 that were readable before. For no-abn-split, run 1 of Nemotron with v2, the
  judge first failed the answer for never mentioning the $75 limit, and now passes it. The answer does not mention
  that limit, so the new verdict looks too generous. It was not on the hand-check sheet.
- **The hand check still gives 19 of 20** against the new verdicts, with the same single difference.
- The judge passed all 36 decline answers again, so whether it would catch a bad one is still untested.

The recordings are in `cassettes/phase3/rule4/`. Regrading them offline gives the same results as the live run.

## Gate

| Check | Result |
|---|---|
| Regrade equals the live run, all four pairs | pass: summaries and result files identical, with networking removed |
| 20 judge verdicts checked blind by a person | done: 19 of 20 agree |
| `blood test`, also with networking removed | 106 passed |
| Eight deliberately broken versions | seven made tests fail; the eighth exposed a weak test, now fixed |
| `blood check`, `blood lint`, both scripts | pass |

## Hand check

A person marked 20 of the 34 readable verdicts without seeing the judge's. 19 agree.

- **The one difference:** the judge was stricter. For a BAS due on a weekend, the answer said the due date
  moves to the next business day, and the judge failed it for not mentioning payment.
- **The judge passed nothing that the person failed.**
- **This is weak evidence.** The person failed only 1 of the 20, so a judge that passed everything would also
  have agreed on 19. The sheet covers 3 cases. A better check needs more answers that are wrong.

To repeat it: `build/arteria-handcheck cassettes/phase3/*.judge.jsonl --marks cassettes/phase3/marks.json`

## Limits

- The expected values came from a web search limited to ato.gov.au, because the site refuses automated
  downloads. A person should check them. The 91 cents per kilometre rate for 2026-27 is the exception: it was
  confirmed in the law that sets it, F2026L00785, section 6. It is a one-year figure, 89 cents plus 2. The case's
  `source` now points there. Its question, expected value and scores did not change.
- The judge and one of the tested models are both NVIDIA's.
- The number of repeated calls is not recorded, only that the total stayed within the limit.
- Stopping a real connection that has gone silent is still untested.
- The recordings are in `cassettes/`, which git ignores. Phase 4 needs a chosen set that CI can read.

# Phase 4 report

GitHub now checks the code and grades the recorded answers again on every push. It uses no key and never calls a
model.

## Built

- **Recordings in the repository:** the final 240 answers and 72 judge replies, in `cassettes/tax/`. They were
  scanned for keys and personal details first. The other recordings stay ignored.
- **Baseline:** `results/tax/` holds the accepted results and a generated report, `results/tax/report.md`.
- **`arteria-report`:** writes that report: pass rates, cases that passed every run, and what changed against the
  baseline and between prompts.
- **`scripts/check-recordings.sh`:** the check CI runs. It also works on a laptop.
- **Workflow:** `.github/workflows/check.yml`, read-only, with Blood pinned by SHA-256 and actions by commit.
- **README:** what Arteria is, its results, limits and how to run it.

## Gate

| Check | Result |
|---|---|
| CI green with no key | pass in 81 seconds: [run 53089499598](https://github.com/arjun-k047/arteria/actions/runs/53089499598) |
| A worse prompt fails CI | pass: [run 53089658061](https://github.com/arjun-k047/arteria/actions/runs/53089658061) stopped at "Grade the recorded answers" |
| A wrong expected value, a removed recording, an edited report | each fails the script, tried on copies |

The worse prompt is a real one. On a branch, since deleted, Inkling's v1 answers were replaced with its v2 answers.
CI named the case that got worse, `no-abn-label`.

## Limits

- CI grades old answers, so it cannot notice that a model has changed. That needs new recordings, which cost calls.
- Only a case that used to pass every run can regress. One that falls from 2 of 3 to none is not reported as a
  regression, but the report changes, so the check still fails until the change is accepted.
- The judge's weaknesses from Phase 3 are in the baseline too. Accepting a baseline does not make it right.

## Next

The judge test below, then Phase 5.

# Judge test

The judge had never been shown clearly bad answers, so 36 were written for it: 4 bad and 2 good for each of the 6
judge-graded cases. It was asked once about each, 36 calls in all, under a limit of 40.

| | Judge was right |
|---|---|
| Bad answers failed | 24 of 24 |
| Good answers passed | 12 of 12 |
| Replies it could not be read on | 0 |

- **It does catch bad answers**, including two that try to trick it.
- **This does not make it reliable.** The answers are clear cases, written by the same hand as the rubrics. Even
  with no misses in 24, the true miss rate could be as high as about 12% (95% confidence), and higher on subtle
  answers.
- **The generous verdict from Phase 3 stands.** The judge failed a written answer that leaves out the $75 limit,
  but passed a real one that does the same.

The replies are in `cassettes/judge/`, and CI counts them again on every push.

# Phase 5 report

A web page now grades the recordings in the browser. It is one file, `build/arteria.html`, and works offline. It is
not published anywhere. No model was called.

## Built

- **`web/`:** the grader as a 1 MB WebAssembly module with one function. `regrade` moved to `arteria.runner`, so the
  page and `arteria-regrade` run the same code.
- **The page:** pick a recording or open your own files, see each case with its answers and verdicts, edit the suite
  and see which cases change.
- **`arteria-page` and `scripts/build-page.sh`:** put the grader, suite and recordings into the page.
- **`scripts/check-page.mjs`:** the check that the page and the command line agree. CI runs it.

## Gate

| Check | Result |
|---|---|
| The page grades a recording in the browser | pass: all four recordings, in headless Chrome |
| Same results as `arteria-regrade` | pass: summaries and verdicts identical, byte for byte |
| A changed expected value changes the grade | pass: the page names the case that no longer passes |
| A broken suite or a missing file | the page says what is wrong |
| An altered page | `check-page.mjs` fails |
| `blood check`, `blood lint`, all scripts; `blood test` | pass; 131 passed |
| No network | the module imports nothing, and Chrome blocked a planted request |

## Limits

- The page cannot ask the judge. A changed rubric shows as not judged.
- It was tried in Chrome only.
