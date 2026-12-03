# hyper-evm-lib: explicit handling of unimplemented simulator actions

A proposed, opt-in change to the test simulator in [hyperliquid-dev/hyper-evm-lib](https://github.com/hyperliquid-dev/hyper-evm-lib), with the tests and one reproducible run behind it. It is a testing-library change. It is not a HyperCore vulnerability, and it implements no missing action.

Upstream base: `4eb7ab044d0a368e0c01ec5b38d5ea48a3e3b427` (`main`, merge of PR #37). Status: prototype, not submitted upstream.

## Observed behaviour

`CoreWriterLib` has encoders for 15 CoreWriter actions. The simulator's `HyperCore.executeRawAction` dispatches 8 of them (kinds 1 to 7 and 13). Any other kind is queued and then falls through the end of the function. `CoreWriterSim.executeQueuedActions` calls the executor with a low-level `call` and keeps only the boolean, so the action counts as successful.

`CancelRepro` (in `logs/reproduction.txt`) shows the consequence. A spot order rests, a cancel is sent (once by cloid using the order's own cloid, once by oid), the price then crosses, and the order still fills. With `revertOnFailure` on, nothing reverts. With `nextBlock(true)` the cancel is not counted as a failure. A test author who sends an unimplemented action gets a green test whether or not the action does anything.

The oid case only shows that an unknown id is ignored. The cloid case is the stronger one because the cloid matches the resting order.

## The change

`patch/explicit-unsupported-actions.patch` (4 files, +246 lines, no deletions):

- `CoreWriterSim.strictUnsupportedActions`, default `false`, with `setStrictUnsupportedActions(bool)` and a `CoreSimulatorLib` wrapper.
- When `true`, `sendRawAction` reverts with `ActionNotSimulated(uint24 kind)` for a kind the simulator does not dispatch.
- `HyperCore.isActionSimulated(uint24)`, a pure predicate listing the dispatched kinds.
- `test/unit-tests/UnsupportedActionTest.t.sol`, 14 tests.

**Which entry point is covered.** Strict mode guards `sendRawAction`, the entry point `CoreWriterLib` calls. It does not guard `CoreWriterSim.enqueueAction`, the simulator's general queue, which the token and native transfer callbacks also use. A pre-encoded executor call for an undispatched kind passed to `enqueueAction` is still queued and runs as a silent no-op, even with strict mode and `revertOnFailure` on (`test_strict_doesNotGuardDirectEnqueueAction`). This is the intended boundary: the guard targets what a contract under test sends through CoreWriter.

**Why enqueue time.** A revert inside the queued execution is swallowed by the low-level call unless `revertOnFailure` is set, and under `nextBlock(true)` it would be counted as the expected failure. A revert in `sendRawAction` happens inside the caller's own transaction, so the test sees it directly. Moving the revert into the executor (mutant B in the run) fails 7 of the 14 tests.

**With `revertOnFailure` on.** The rejection is still synchronous, at `sendRawAction`, with `ActionNotSimulated`, not the execution-time "CoreWriter action failed" message. Nothing is queued, so `nextBlock` does not revert, and `nextBlock(true)` still reports "Expected revert, but action succeeded" (`test_strict_withRevertOnFailure_rejectsAtSend_notAtNextBlock`, `test_strict_rejectionIsNotCountedAsExpectedFailure`).

**Event.** A dispatched action sent in strict mode still emits `RawAction` with the same payload (`test_strict_supportedAction_stillEmitsRawAction`). A rejected action emits nothing because the call reverts.

The error means only that this test library has no handler for the kind. It does not say what HyperCore does with that action.

## What it leaves unsupported

- Every undispatched action is still unimplemented. Strict mode only makes that visible.
- "Dispatched" is not "faithful". Kinds 1 to 7 and 13 have a branch; their behaviour was not reviewed here beyond spot orders. See `docs/coverage-matrix.md`.
- Strict mode is a test-library rule applied at enqueue time. It can reject a call a real deployment would send, because this repository makes no claim about how HyperCore handles these actions.
- It cannot catch a test that never sends the action, that goes through `enqueueAction`, or that asserts nothing.

More in `docs/limitations-and-overlap.md`, including overlap with upstream issue #11 and PRs #34, #38, #39.

## Reproduce

Needs Foundry and network access to clone the upstream repository and fetch its two submodules. Everything runs from fresh clones; nothing is read from a previous checkout.

```sh
scripts/reproduce.sh [WORKDIR]
```

The script clones upstream, checks out the pinned commit, applies the patch, and runs these steps, printing each command, its exit code and a pass/fail check on the expected result:

1. Baseline, `tests/UnsupportedActionRedGreen.t.sol` on unmodified upstream: exits 1 with `1 passed; 2 failed`. The failures are the assertions `cancel was accepted in strict mode` and `strict-mode setter not present`; the script also checks that there is no compile failure.
2. Baseline, `tests/CancelRepro.t.sol` (the original behaviour): 4 passed.
3. Patched tree, same red/green file: 3 passed.
4. Patched tree, `UnsupportedActionTest`: 14 passed. Existing `OfflineTest`: 5 passed.
5. Mutant A (strict check removed): exits 1; 6 of 14 fail.
6. Mutant B (revert moved into the executor, enqueue check removed): exits 1; 7 of 14 fail.
7. Restored tree: 14 passed.

`tests/UnsupportedActionRedGreen.t.sol` uses only low-level calls so the same file compiles on both trees. It is evidence, not part of the patch.

## Evidence and provenance

`logs/reproduction.txt` is the output of one run of `scripts/reproduce.sh`: 18 checks, 0 failed, script exit 0.

| Item | Value |
|---|---|
| Upstream commit | `4eb7ab044d0a368e0c01ec5b38d5ea48a3e3b427` |
| Submodules | forge-std `8bbcf6e` (v1.10.0), openzeppelin-contracts `c64a1ed` |
| Patch SHA-256 | `f93506a4a149c918930804fef2964d7be32823c1c294ff654e86a2e6e0865c0c` |
| Foundry | forge 1.7.1 (solc 0.8.33 chosen by the project config) |
| Platform | macOS arm64 laptop |
| Run | 3 Dec 2026 (UTC) |

Regression paths checked: legacy mode accepts and silently ignores a cancel (with `revertOnFailure` on); legacy `nextBlock(true)` still reports "Expected revert, but action succeeded"; strict mode still places and fills a supported spot limit order with `revertOnFailure` on; the five existing `OfflineTest` tests. The full upstream suite and the fork-dependent tests were not run.

Formatting: `forge fmt --check` reports no differences in the lines this patch adds. It does report differences in two older upstream functions in `CoreSimulatorLib.sol`, which the patch leaves alone.

## Licence

MIT, see `LICENSE`. The patch and test files include context from, and extend, hyper-evm-lib (MIT, Copyright (c) 2025 Obsidian Audits).
