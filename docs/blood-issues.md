# Blood issues found while building Arteria

A local log of problems in Blood itself, kept so they can be reported upstream later. Nothing here has
been posted.

- **Version:** `blood 0.0.29 (#60aab0c7, store vintage #0a10e4f8)`, the latest release on 1 January 2027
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
| 1 | Generic function in a layer `defer` is refused | Bug | None found; related #11946, #8309 |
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

Best candidate for a new report: 1. Entries 2 and 3 are next.

## 1. Generic function in a layer `defer` is refused

**Kind:** bug, with an error that gives no reason.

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

- **Expected:** `blood check` accepts it, or says that a layer `defer` cannot call a generic function.
- **Actual:** `[check] unsupported construct: layer_step (app.S.Live) (in app.blood:4:1)`. The line is the
  layer's, not the `defer`'s. With `drop_it<u64>(c)` the error is the same, from `[contract]`.
- **Narrowed down:** it passes with `fn drop_it(x: u64)`, and the generic `defer` passes in an ordinary
  function body.
- **Where it matters:** `defer std.sync.Shared.release_mutex(move c)` is refused for the same reason, so a
  layer cannot directly release a shared mutex it owns.
- **Workaround in Arteria:** a non-generic helper, `release`, in the `model` package.
- **Upstream:** none found. [#11946](https://github.com/anomalyco/blood/issues/11946) is a `defer` of a
  function value; [#8309](https://github.com/anomalyco/blood/issues/8309) is a method call on 0.0.23.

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

## Checked and not worth reporting

These cost time but are documented, or the error already says what to do:

- No plain type aliases: `type Names = Vec<str>` is refused with a clear hint. A request for them,
  [#2832](https://github.com/anomalyco/blood/issues/2832), is closed.
- `let _ = fork { .. }` is refused because a task must be consumed.
- Private names are shared by all files of a namespace, tests included.
- A lowercased slice, `std.text.ascii_lower_str(t[0..1])`, needs `.clone()` to be returned.
- `blood new` in a workspace does not add the package to `members`; its output says to do so.
- `Env.TestControl.set`, as named in the testing guide, works. So does `Env.Test.set`.
