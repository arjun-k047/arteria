# Blood issues found while building Arteria

A local log of problems in Blood itself, kept so they can be reported upstream later. Nothing here has
been posted.

- **Version:** `blood 0.0.29 (#60aab0c7, store vintage #0a10e4f8)`, the latest release when this log was started. The repros
  were run again on `blood 0.0.30 (#b47e811c, store vintage #0a10e4f8)` on 1 January 2027, except 8, 9, 12 and 16,
  and gave the same results.
- **Platform:** Arch Linux x86_64, Clang 23.1.7
- Every repro below was run on that version. Each is an `app.blood` next to a `package.blood` holding
  `Package { name: "app" }`, unless the entry says otherwise.
- "Upstream" is the result of a read-only search of
  [anomalyco/blood issues](https://github.com/anomalyco/blood/issues), open and closed. "None found" means
  the search found no match, not that none exists.

## How to contribute

Blood's `CONTRIBUTING.md` says outside pull requests are not accepted and may be closed automatically.
Contributions are issues: one problem each, on the latest release, with a minimal repro, without patches
or suggested fixes. Search for duplicates again first, and comment on an existing issue only with a
distinct repro or new version or platform data. The limit is 5 new issues an hour and 10 a day.

## Summary

| # | Issue | Kind | Upstream |
|---|---|---|---|
| 1 | A generic call in a layer `defer` is refused without a reason | Rough edge | Related: #11946 |
| 2 | `caps: []` does not stop a function asking its caller for `Fs` | Missing feature | None found |
| 3 | `T.check` is refused for a refined `str` | Missing feature, doc gap | None found; related #12813 |
| 4 | A refined `Vec` type is accepted but no value can be made | Bug | #3287 (struct base) |
| 5 | A parameter hides a package and the error does not say so | Rough edge | #590 |
| 6 | `"$c"` is refused for a character | Rough edge | #9405 |
| 7 | `--engine vm` refuses tests that use `MemFs` | Missing feature | #2746 |
| 8 | `blood test --seeds` uses one core | Missing feature | #7480 |
| 9 | `toml` cannot decode into a struct | Missing feature | #11489 |
| 10 | `std.perf.stats` cannot compare pass rates | Missing feature | None found |
| 11 | `for_n_bounded` callbacks cannot forward a failure | Missing feature | None found |
| 12 | `http` needs `.Process` | Rough edge | None found |
| 13 | `with_timeout` giving a `str` is refused inside a layer | Bug | #395 |
| 14 | `match move` with a nested pattern gives `view_escapes` | Bug | #1428 |
| 15 | The guide's wording on layer order is easy to read backwards | Doc gap | #951, closed |
| 16 | The HTTP stub cannot give a different reply each time | Missing feature | None found |

No entry needs a new bug report. Entries 1, 4 and 13 add a distinct repro to an open issue, which Blood's rules ask for
as a comment. The entries with nothing upstream are requests for features, not bugs.

Phase 4, which ran Blood on GitHub's Ubuntu 24.04 machines with their own Clang, found no new issues.

## 1. A generic call in a layer `defer` is refused without a reason

**Kind:** rough edge. The limit itself is documented: the effects guide allows "one direct non-generic call,
no nested args". The error does not say so.

```blood
namespace app
service S { fn n() -> u64 }
fn drop_it<T>(x: T) { }
layer S.Live: S {
    let c: u64 = 1
    defer drop_it(c)
    fn n() -> u64 { c }
}
test "s" { provide { S.Live } { assert S.n() == 1 } }
```

- **Expected:** the error says that a layer `defer` cannot call a generic function, and points at it.
- **Actual:** `[check] unsupported construct: layer_step (app.S.Live) (in app.blood:4:1)`. The line is the
  layer's, not the `defer`'s. With `drop_it<u64>(c)` the error is the same, from `[contract]`.
- **Where it matters:** `defer std.sync.Shared.release_mutex(move c)` is refused for this reason.
- **Workaround in Arteria:** small non-generic helpers, such as `release` in `live/src/limit.blood`.
- **Upstream:** no exact match. [#11946](https://github.com/anomalyco/blood/issues/11946) (open) is the same
  unhelpful error for a `defer` of a function value.

## 2. `caps: []` does not stop a function asking its caller for `Fs`

**Kind:** missing feature. The packages guide documents the behaviour: "`caps` does not block caller-passed
`needs`".

With `Package { name: "app", caps: [] }`:

```blood
namespace app
pub fn leak(p: str) -> bool needs { std.sys.Fs } { let t: Option<str> = try std.sys.Fs.read_text(p); t is .Some(_) }
```

- **Wanted:** a way to declare that no function in a package may need a host service.
- **Actual:** `ok: check`. Providing `std.sys.SystemFs` inside the function is refused, as it should be.
- **Workaround in Arteria:** `core/src/purity_tests.blood` stores each public function as a plain `fn`
  value, and `scripts/check-purity.sh` fails if one is missing from that test.
- **Upstream:** none found.

## 3. `T.check` is refused for a refined `str`

**Kind:** missing feature, and a doc gap: the language guide shows `check` on a number and does not say
that `str` is different.

```blood
namespace app
pub type Short = str where self.len() <= 3
test "s" { assert Short.check("abcd") is .None }
```

- **Expected:** `None`, as `Percent.check(101)` gives for a refined `u64`.
- **Actual:** ``unsupported_type: a `str` check would move borrowed bytes into `Some`: use the trap form
  `T(s)` until refined str is supported``. The trap form works, but it stops the program, so it does not
  suit input from a file.
- **Workaround in Arteria:** the suite loader checks for empty text by hand and fails with `BadSuite`.
- **Upstream:** no open request found. [#12813](https://github.com/anomalyco/blood/issues/12813) (closed)
  is about a hint that recommended this refused form.

## 4. A refined `Vec` type is accepted but no value can be made

**Kind:** bug.

```blood
namespace app
pub type Few = Vec<u64> where self.len() >= 1
test "v" { let v: Vec<u64> = [1]; let f = Few(v) }
```

- **Expected:** `Few(v)` works, or the `type` line is refused.
- **Actual:** the error is at the use: `unsupported_type: an aggregate base cannot carry a law yet:
  aggregate checks are not built`. `Few(move v)` is refused with `convention_mismatch`.
- **Workaround in Arteria:** plain `Vec` fields, with the length checked in the suite loader.
- **Upstream:** [#3287](https://github.com/anomalyco/blood/issues/3287) (open) reports the same error for a
  struct base.

## 5. A parameter hides a package and the error does not say so

**Kind:** rough edge.

```blood
namespace app
pub fn up(std: str) -> str { std.text.ascii_lower_str(std) }
```

- **Expected:** the error says that the parameter `std` hides the package `std`.
- **Actual:** ``unknown_field: no `text` field on this type``. Arteria met it with a parameter called
  `regex`.
- **Workaround in Arteria:** the parameter has another name.
- **Upstream:** [#590](https://github.com/anomalyco/blood/issues/590) (open), reported on 0.0.19.

## 6. `"$c"` is refused for a character

**Kind:** rough edge.

```blood
namespace app
test "c" { for c in "ab".chars() { assert "$c" != "" } }
```

- **Expected:** the character as text, or a hint that names `std.text.push_char`.
- **Actual:** ``trait_impl: no impl of `std.Show` for `std.text.Char` ``, with a hint to write a wrapper
  struct.
- **Workaround in Arteria:** `std.text.push_char`.
- **Upstream:** [#9405](https://github.com/anomalyco/blood/issues/9405) (open). The error now names the
  type, which it did not on 0.0.25; the hint is still the wrapper struct.

## 7. `--engine vm` refuses tests that use `MemFs`

**Kind:** missing feature.

```blood
namespace app
test "m" { provide { std.sys.MemFs } { std.sys.write_text("a", "b")?; assert std.sys.Fs.read_text("a")? == "b" } }
```

- **Expected:** `blood test --engine vm` runs it, because `MemFs` keeps files in memory.
- **Actual:** `refused app.m: host effects require native execution`. It passes natively. One test
  therefore cannot combine in-memory files with virtual time on the VM.
- **Workaround in Arteria:** file tests run natively, and virtual-time tests use no files.
- **Upstream:** [#2746](https://github.com/anomalyco/blood/issues/2746) (open) reports the same refusal on a
  machine without Clang.

## 8. `blood test --seeds` uses one core

**Kind:** missing feature (speed).

```blood
namespace app
fn work(n: u64) -> u64 { let x = n; for i in 0..2000 { x = (x * 31 + i) % 1000003 }; x }
test "p1" (seed: u64, mut t: std.Tape) { assert work(t.pick(1000)) < 1000003 }
test "p2" (seed: u64, mut t: std.Tape) { assert work(t.pick(1001)) < 1000003 }
test "p3" (seed: u64, mut t: std.Tape) { assert work(t.pick(1002)) < 1000003 }
test "p4" (seed: u64, mut t: std.Tape) { assert work(t.pick(1003)) < 1000003 }
```

- **Expected:** `blood test --seeds 0:4000` spreads the tests or seeds over the cores.
- **Actual:** 9.8 s at 101% CPU on 8 cores. One such test alone takes 2.4 s. These tests use no host
  services.
- **Workaround in Arteria:** run one property at a time with `-k`; several commands can run side by side.
- **Upstream:** [#7480](https://github.com/anomalyco/blood/issues/7480) (open).

## 9. `toml` cannot decode into a struct

**Kind:** missing feature.

- **Repro:** none needed; `toml` parses to a `toml.Value` and has no typed decode.
- **Wanted:** decode into a struct, with errors that name the TOML line or key.
- **Workaround in Arteria:** `core/src/suite.blood` reads the `toml.Value` by hand. Going through JSON also
  works, but ignores unknown fields.
- **Upstream:** [#11489](https://github.com/anomalyco/blood/issues/11489) (open).

## 10. `std.perf.stats` cannot compare pass rates

**Kind:** missing feature. The module is built for durations, so this is a request for something new.

```blood
namespace app
test "s" { let _ = dbg(std.perf.stats.analyze_ns([1,1,1,1,1,1,0,1], [0,1,1,0,1,0,0,1], std.perf.stats.VerdictConfig.default())) }
```

- **Wanted:** a comparison for pass/fail samples, where higher is better.
- **Actual:** `Inconclusive`, with reason `InvalidSamples`.
- **Workaround in Arteria:** `compare` in `core/src/results.blood`.
- **Upstream:** none found.

## 11. `for_n_bounded` callbacks cannot forward a failure

**Kind:** missing feature. The error is clear.

```blood
namespace app
fn work(i: u64) -> u64 fails { std.Malformed } { if i > 9 { fail std.Malformed { at: i } }; i }
pub fn go() -> u64 needs { std.tasks.Tasks } fails { std.Malformed } { std.tasks.for_n_bounded(3, 2, |i| { let _ = work(i)? }); 1 }
```

- **Wanted:** the failure reaches the caller, as `Shared.with_mutex` allows.
- **Actual:** `undeclared_failure`, with a hint to handle it inside the callback.
- **Workaround in Arteria:** the callback turns the failure into a value with `try`.
- **Upstream:** none found.

## 12. `http` needs `.Process`

**Kind:** rough edge.

A package with `caps: [.Net, .Clock, .Scheduler, .Fs, .Random]` that depends on `http` from `.Blood`, with the
same list as the dependency's `caps`:

- **Expected:** an HTTPS client can be used without permission to start programs, or the guide says why not.
- **Actual:** `blood pkg lock` refuses: `cannot grant 'http' capability '.Process': package 'app' own caps
  ceiling does not include '.Process'`.
- **Workaround in Arteria:** `.Process` is granted in the packages that use `http`, and `core` and
  `offline` do not depend on it.
- **Upstream:** none found.

## 13. `with_timeout` giving a `str` is refused inside a layer

**Kind:** bug.

```blood
namespace app
service M { fn ask(q: u64) -> str }
layer M.T: M needs { std.tasks.Tasks } {
    fn ask(q: u64) -> str {
        try { with_timeout(std.time.seconds(5)) { "b" } } catch { std.tasks.Timeout => "late" }
    }
}
```

- **Expected:** accepted, as the same body is in an ordinary function.
- **Actual:** `[access] unsupported closure: a closure or function can be stored or returned only as a
  fn(T) -> R, and only if it captures nothing`, although nothing is stored, returned or captured.
- **Narrowed down:** the same layer is accepted when the result is a `u64` or a `Vec<u64>`, and when the op
  calls a function that holds the `with_timeout`.
- **Workaround in Arteria:** the time limit is in a runner function, not in a layer.
- **Upstream:** [#395](https://github.com/anomalyco/blood/issues/395) (open) is the same refusal with
  `Mutex.with`, which was fixed by 0.0.23. Its closed duplicate
  [#2018](https://github.com/anomalyco/blood/issues/2018) shows that any closure in a layer op returning `str` can
  trigger it.

## 14. `match move` with a nested pattern gives `view_escapes`

**Kind:** bug.

```blood
namespace app
pub enum Bad { Missing, Old { why: str } }
fn find(q: str) -> Result<str, Bad> { if q == "a" { .Ok(q.clone()) } else { .Err(Bad.Missing) } }
pub fn cached(q: str) -> str { match move find(q) { .Ok(a) => a, .Err(.Missing) => "x", .Err(_) => "y" } }
```

- **Expected:** `a` is owned, because of `match move`.
- **Actual:** `[access] rejected view_escapes: borrowed view`. Without the nested `.Err(.Missing)` arm it is
  accepted.
- **Workaround in Arteria:** `Model.Cache` tests for `.Err(.NoAnswer { .. })` with `is` first, then uses `?`.
- **Upstream:** [#1428](https://github.com/anomalyco/blood/issues/1428) (open).

## 15. The guide's wording on layer order is easy to read backwards

**Kind:** doc gap. The effects guide says that in `provide { S.Live, S.Auth, S.Log }`, "`S.Log`" is
"innermost". That can be read as closest to `S.Live`. It is the opposite: the last layer is asked first.

```blood
namespace app
service M { fn ask() -> str }
layer Base: M { fn ask() -> str { "b" } }
layer M.A: M needs { M } { fn ask() -> str { "A(${M.ask()})" } }
layer M.B: M needs { M } { fn ask() -> str { "B(${M.ask()})" } }
test "order" { provide { Base, M.A, M.B } { assert M.ask() == "B(A(b))" } }
```

- **Expected:** the guide says which layer a call reaches first.
- **Actual:** the test passes, so a call reaches `M.B`, then `M.A`, then `Base`.
- **Where it matters:** with retries and a rate limit in the wrong order, repeats escape the limit.
- **Workaround in Arteria:** the order is written down in `docs/tech.md` and tested.
- **Upstream:** [#951](https://github.com/anomalyco/blood/issues/951) (closed) reports the order differing from
  the documentation on 0.0.19.

## 16. The HTTP stub cannot give a different reply each time

**Kind:** missing feature.

- **Repro:** none needed. Each `http.StubRoute` holds one reply, and there is no way to queue several.
- **Wanted:** "429 first, then 200" for one path, which is what a retry test needs.
- **Workaround in Arteria:** a small test layer above the HTTP one refuses the first ask
  (`app/src/stack_tests.blood`).
- **Upstream:** none found.

## Checked and not worth reporting

These cost time but are documented, or the error already says what to do:

- No plain type aliases: `type Names = Vec<str>` is refused with a clear hint. A request for them,
  [#2832](https://github.com/anomalyco/blood/issues/2832), is closed.
- `let _ = fork { .. }` is refused because a task must be consumed.
- Private names are shared by all files of a namespace, tests included.
- A lowercased slice, `std.text.ascii_lower_str(t[0..1])`, needs `.clone()` to be returned.
- `blood new` in a workspace does not add the package to `members`; its output says to do so.
- `Env.TestControl.set`, as named in the testing guide, works. So does `Env.Test.set`.
