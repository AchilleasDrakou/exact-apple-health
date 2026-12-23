# Exact 3 example

A small Exact 3 app that installs the health module and checks it against the real Health store. One screen of buttons, a line for every check and the totals on top.

The samples are synthetic and dated 2019. Use a simulator, or a test phone with no health data in 2019.

## The entitlement comes first

**Exact 3 main does not sign the HealthKit entitlement for a module yet** ([expo/exact issue 7525](https://github.com/expo/exact/issues/7525)). Without it the app builds, installs and opens, but no HealthKit request works: Apple's sheet never shows, reads and the request answer `failed` with `Missing com.apple.developer.healthkit entitlement.`, and saves answer `requestHealthAuthorization`. There is no setting in `app.json` for it.

Until that changes, add the key in your own Exact checkout. In `apple/stamp/src/plist.rs`, function `Entitlements::plist`, add this line after the one for `com.apple.developer.applesignin`:

```rust
w.0.push_str("  <key>com.apple.developer.healthkit</key>\n  <true/>\n");
```

This is for local tests only. It puts HealthKit in every app that checkout builds.

## Run

You need a Mac with Xcode, a checkout of [Exact](https://github.com/expo/exact) set up as in its start guide, with the TypeScript tools and the Rust target `aarch64-apple-ios-sim`, and a simulator that is running.

```sh
# in this folder: copy the module into the app (ignored by git)
rm -rf modules/health
sh ../../exact3/install.sh .

# in the Exact checkout: the first line is needed once and takes several minutes
cargo run --locked -p exact-apple-tool -- prebuild simulator
cargo run --locked -p exact-apple-tool -- build simulator --app /path/to/example/exact3/app.contract development
```

The last command prints where the `.app` is. Install it with `xcrun simctl install booted <that path>` and open it. `exact dev ios` cannot run this app, because its ready-made host does not load an app's own Swift.

Run the first two lines again after a change to `exact3/` or `Sources/`.

`exact check ios --strict` and `exact test` run here too. They check the types and that the app opens. They do not touch Health.

## Steps

Press the buttons from left to right and wait for `finished` each time.

| Button | testId | What it proves |
|---|---|---|
| Before | `step-before` | On a fresh install: the status is `prompt`, and a read or a write answers `requestHealthAuthorization`. Skipped once you have asked |
| Ask | `step-ask` | `requestHealthAuthorization` from a press, Apple's sheet, then `healthStatus` |
| Write | `step-write` | `saveHealthSamples` and `saveHealthWorkout`, and a value without a unit |
| Read | `step-read` | Every read compared with a value worked out by hand, pages of 2 with a cursor and a null cursor, and mistakes that answer a status |
| Change | `step-change` | `healthChanged` names the type that was just saved. Press it after Read: the stream only speaks about types that were read |
| Let go | `step-let-go` | A read of a year is replaced by a read of a day while it runs. Only the day answers |
| Clean up | `step-clean-up` | `deleteHealthSamples`, and `healthChanges` reports the deletions since the cursor from Read |

The totals are in `summary`, the running step in `state`, the answer to Ask in `request`, and each check in `line-<name>`.

Refuse everything on Apple's sheet to see the other half: saves answer `denied`, reads answer `ok` with no data, and no line says that a read was refused.

Expected after a fresh install and one press of each button, seen in an iOS 27.1 simulator:

| Apple's sheet | Totals |
|---|---|
| everything allowed | 68 passed, 0 failed, 0 skipped |
| everything refused | 33 passed, 0 failed, 34 skipped |

If a fresh install starts with `state is unknown` and reads answer `failed`, look at the message. The entitlement is one reason. Another is the Health service of the iOS 27.1 simulator, which runs out of open files after many saves and deletes. Restart the simulator.

## What it cannot check

- The points of a route, an ECG or a heartbeat series, and rings. Apps cannot write them, so the checks only cover the answer for "nothing there".
- The `locked` status, which needs a locked phone.
- Signing for a phone.
