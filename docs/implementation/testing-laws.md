# Laws and proofs

This page is for a contributor. It says what a law is, how to run the laws of `laws/` and
what to do when a proof breaks.

## What a law is

A law is a statement about a function of logex that must be true for every input. A test
of the suite tries some inputs. A proof covers all of them.

You write a law in Elixir, with 2 parts. `requires:` says which inputs the law is about.
`ensures:` says what is true of the result. You write the proof in the language of Lean,
a proof program. The library Lynx translates the compiled function, and each function that
it calls, into Lean. Then the kernel of Lean checks the proof.

A proof covers the model of the BEAM that Lynx has. Thus it trusts the translation. It
also depends on the compiled code. A change of Elixir, of OTP or of the code can break a
proof while the law stays true.

## What the laws say

| Law | What it says | The code |
|---|---|---|
| `wrap` | For each of the 8 integer types and each integer, the stored value is in range and equal modulo 2 to the width. It gives power exactly when nothing is lost | `lib/logex/wrap.ex` |
| `fetch_after_put` | An element that you put into an array is the element that you fetch | `lib/logex/array.ex` |
| `put_keeps_others` | A put changes no other element | `lib/logex/array.ex` |
| `nearest` | For each integer and each number of kept bits, the result is a multiple of the last kept bit. It is no more than half of that bit away. If it is exactly half, the last kept bit is 0 | `lib/logex/real.ex` |
| `next_due` | A due time that came moves past the present time by whole intervals, and no more than 1 interval past it. A due time that did not come stays | `lib/logex/phase.ex` |

The law `nearest` is about the integer, before the BEAM makes a float from it. Lynx says
that `:erlang.float/1` rounds 1 time. Erlang/OTP 28 rounds an integer of 2^64 or more 2
times. Thus a law about the float can be green while the value is wrong. Do not write a
law that depends on `:erlang.float/1`. Tests of the suite show that each integer written
into a real goes through this function, with 24 and 53 bits.

The law `next_due` does not include the count of missed periods. The tests of the scheduler
hold that count.

The 2 laws of arrays are true for an array of each size, with 1 or more subscripts.
They do not cover each read and write of the runtime. For 1 subscript, the runtime
reads and writes an array itself. It does not call `Array.put/3` there.

## How it is built

`laws/` is a separate project, with logex as a path dependency. Thus logex keeps no
dependency, and the suite needs no Lean.

| File | What it holds |
|---|---|
| `laws/mix.exs` and `mix.lock` | logex, and Lynx at 1 commit |
| `laws/lean-toolchain` | The version of Lean. No other file names it |
| `laws/test/*_laws_test.exs` | The laws, in Elixir |
| `laws/test/integer/`, `array/`, `real/` and `phase/` | The proofs, in Lean |
| `.github/workflows/laws.yml` | The run of the laws in CI |

The workflow "Laws" runs the laws on each push and each pull request. A law that fails
makes its run red, on the commit and on the pull request. It blocks no merge.
`scripts/gate.sh` does not run the laws, and `scripts/release.sh` does not read this run.

## Run the laws

You must have the [pinned toolchain](../contributing/toolchain.md#the-pinned-versions) and
about 4 GB of free disk. The first run also needs the network.

1. Install [Elan](https://github.com/leanprover/elan), which installs Lean. Its directory
   `~/.elan/bin` must be on your path.
2. Go into the directory `laws/`, and do these commands:

```console
$ mix deps.get
$ mix test
```

The first run installs Lean and builds the Lean library of Lynx. This takes some minutes,
for example 6 minutes on 4 cores. A later run takes less than 1 minute. The run is green
when it exits with 0.

Lynx keeps a record of each proof that it checked, under `laws/_build`. To check each
proof again, put `LYNX_CACHE=0` before `mix test`, as CI does.

Do not run the laws while the suite runs. The suite has tests of time.

## When a proof breaks

A red run shows the goal that Lean cannot prove. It does not show a wrong input.

1. Find out if the law is false. A law is also a function, which raises on a wrong input.
   Add a test to the file of the law that calls it with values at the limits. Run it with
   `mix test --exclude laws`. This needs no Lean after Lynx is built.
2. If a call raises, the code is wrong. Correct the code, and add a test of the suite for
   the input.
3. If each call passes, the compiled code changed. Do the command of the block after this
   list. It writes the Lean translation under `laws/tmp/`.
4. Change the proof in the file `.lean` to fit the translation.

```console
$ LYNX_DEBUG=lean mix test
```

Do not remove a law or make it weaker to get a green run. If you cannot repair a proof,
tell the maintainer. The red run blocks no merge.

A change of the pinned toolchain or of Lynx needs these changes:

| Change | What to do |
|---|---|
| Elixir or Erlang/OTP | Change `laws/mix.exs` and `laws.yml` with the other files of [the pinned versions](../contributing/toolchain.md#how-to-change-it) |
| Lynx or Lean | Read the new commits of Lynx. Change the commit in `laws/mix.exs`. Name a commit, not a branch. Put the Lean version of that commit into `laws/lean-toolchain`. Do `mix deps.update lynx` |

## Why it is built this way

- Decision 703 tries Lynx with 2 laws of integer arithmetic and of arrays. Each result
  of integer arithmetic and of a number conversion goes through 1 function, and a test can
  only sample 64-bit values.
- A law can call only public functions. Thus the function that wraps is in
  `lib/logex/wrap.ex`, apart from the runtime, whose public functions are the
  [host contract](../../guides/reference/glossary.md#host-contract).
- Decision 726 adds the laws `nearest` and `next_due`. The function of the due times is in
  `lib/logex/phase.ex` for the same reason. If Lean cannot find that a
  recursive function ends, its group of laws has a `termination_suffix`, as `nearest` has.
- Decision 727 moves Lynx to the latest commit of its branch `main`.
- The laws are a trial. Judge it after the next change of the toolchain or of these
  functions. Did a law find a defect, and how long did the repair of a proof take?

## See also

- [The test strategy](testing-strategy.md): the kinds of test of the suite.
- [Dialyzer and CI](../contributing/dialyzer-and-ci.md): the workflows of CI.
