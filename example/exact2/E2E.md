# End to end

The run uses the real Health store: `ios --run`, or the driver with `--bind exact-apple-health`. Without `--bind` the driver answers from the package's substitute and every check fails.

## By hand

1. Start from a simulator where the app was never installed (delete the app first).
2. `bun exact.mjs ios --run --sim "<name>"`.
3. Open **Checks**. Press **Ask permission**, answer Apple's sheet (see below).
4. Press **Write known samples** and wait for `running` to go. It saves about 2,500 samples.
5. Press **Read back and compare**.
6. Press **Clean up**.
7. Read the top line: `checks: P passed, F failed, S skipped`. A failed line says `fail: expected X got Y`.

Run the steps in one launch: the totals live in the running app. Writing again is safe, it removes earlier samples first.

## Driven

```sh
bun exact.mjs agent ios --sim <udid> --bind exact-apple-health --touch platform \
  "clock data" "tap tab-checks" "tap check-ask" "tree"
```

Answer the sheet (a person, or your device tool), then in a second drive:

```sh
bun exact.mjs agent ios --sim <udid> --bind exact-apple-health \
  "clock data" "tap tab-checks" \
  "tap check-ask" "clock data" \
  "tap check-write" "clock data" \
  "tap check-read" "clock data" \
  "tap check-cleanup" "clock data" "tree"
```

Read `checks-summary`, `result-ask`, `result-write`, `result-read`, `result-cleanup` and the `check-line-*` texts. While `checks-running` is in the tree, run `clock data` again. Whether the driver can press the permission sheet itself is not verified.

For the Today screen add `--epoch now`: the driver's clock starts on 2026-01-01 otherwise. Its time zone is UTC unless `--time-zone` is given.

## Permission sheet variants

Each needs a fresh install (delete the app, then run it again). Wait about 10 seconds after installing: Apple clears the old answers a few seconds late, and an app that asks before then gets them back without a sheet. If the sheet does not appear, erase the simulator.

### Allow all ("Turn On All", then Allow)

- Every line says `pass`: `checks: 130 passed, 0 failed, 0 skipped` (ask 18, write 31, read 65, clean up 16).

### Deny all (leave every switch off, then Allow)

Whether "Don't Allow" records the same thing is not verified.

- Ask: `Health is available`, `state after asking` and `no read is called granted or denied` pass. Each write access line says `skip: denied by the person`.
- Write: each line says `skip: write denied (save answered NotAllowedError denied)`.
- Read: each `read <type> is not an error` passes and `nothing is visible without access` passes with `0 samples`. Comparisons are skipped. `standTime` and `exerciseTime` pass with `no data`.
- Today: every row says `No data`. No row and no message says that reading was denied.
- Clean up: every line is skipped.

### Allow some

Turn off writing **Steps** and **Weight**, and reading **Heart Rate**. Leave the rest on.

- Ask: the two write access lines are skipped, the others pass.
- Write: steps and weight say denied. The others pass.
- Read: checks that need steps or weight are skipped. Heart rate checks still pass: an app always sees what it wrote itself, even with reading off. Data from other sources stays hidden, and the app cannot tell.
- Today, on a day with heart rate data from another source: `No data`, not denied.

Also try the reverse (writing all on, reading all off): the checks should still pass, for the same reason. Not verified.

To change access later: Health app, your profile, Apps, this app.

## Expected values that are not yet proven on a device

If one of these fails, it may be a fact about HealthKit and not a bug: a deletion is reported when the first call gave `start`; an app reads its own data with reading off; a bad unit answers `invalid` before write access is looked at.

## Not checkable in a simulator

- Background delivery while the app is closed. The package does not offer it.
- Real Apple Watch data, and that phone and watch steps are counted once.
- Signing for a phone (HealthKit profile and entitlement) and `ios --device`.
- The `locked` error, which needs a locked phone.
