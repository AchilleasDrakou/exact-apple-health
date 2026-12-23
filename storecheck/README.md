# Store check

A small iOS app that runs AppleHealthCore against the real HealthKit store of a simulator. It is not part of the package.

It checks two things:

- **The package does what `docs/API.md` says.** The known samples are written with plain HealthKit calls in `app/Seed.swift`, with literal values, units, dates and zones, and read through `AppleHealth`. Then the reverse: saved through `AppleHealth`, read back with plain HealthKit calls.
- **Parity with react-native-health 1.19.0.** Its own Objective-C sources are compiled unchanged over a small shim of the React headers they import. Its methods and ours read the same samples. Both answers are compared with literals. Where `docs/API.md` says we differ on purpose, the difference itself is checked.

## Run it

You need Xcode with an iOS simulator on an Apple silicon Mac. Use a simulator of its own: the check refuses to run when Health holds data from another app.

```sh
storecheck/build.sh
xcrun simctl create "Store check" "iPhone 17"
xcrun simctl boot "Store check"
open -a Simulator
xcrun simctl install "Store check" storecheck/.build/StoreCheck.app
xcrun simctl launch "Store check" dev.example.exactapplehealth.storecheck
```

`build.sh` downloads react-native-health from npm on every machine once, checks its sha512 and unpacks it into `.rnh`, which git ignores.

1. Press **Ask**, turn on everything on both pages of Apple's sheet, and allow. The first press on a fresh install also records what the API answers before any question.
2. Press **Run**.
3. Read the report:

```sh
data=$(xcrun simctl get_app_container "Store check" dev.example.exactapplehealth.storecheck data)
plutil -extract counts json -o - "$data/Documents/report.json"
```

**Clean up** deletes what this app saved. HealthKit does not let an app delete anything else. A run starts with the same clean up, so running twice gives the same result.

Once permission was given, a run needs no tap:

```sh
xcrun simctl launch --terminate-running-process "Store check" dev.example.exactapplehealth.storecheck -run YES
```

## The report

`Documents/report.json` holds `finished`, `counts`, `groups`, `seconds`, `system` and `checks`. A check has a `name`, a `group`, a `result` (`pass`, `fail` or `skipped`), and what was `expected` and what we `got`.

`Documents/report.jsonl` gets each check as it happens. When the app dies during a run, the next launch adds a failed check that names the group, and writes `report.json` from what was kept.

- `recorded, not judged` marks a fact about HealthKit or react-native-health that nobody promises. It counts as a pass and is there to be read.
- `skipped` always says why.
- A group has a time limit. A method that never answers is reported and the run goes on.

By its source, react-native-health ends the app when asked for the latest peak flow and there is none. That is only tried with `-run YES -crashProbes YES`, after the report is complete. Launch the app once more to see the outcome.

## What it does not prove

- Anything that takes a real iPhone, a watch or a second app: merging a phone and a watch, locked data, device policies, background changes, ECG voltages, activity rings with numbers, and reading only part of what another app saved.
- Types that no app may write, such as stand time. The check sees that nothing recorded reads as nothing.
- A refused permission. Everything is allowed here.
- The Exact 2 and Exact 3 adapters. Only the Swift core is linked in.
- The package's own request as the first question of an install. The app asks first with plain HealthKit, to catch the exception HealthKit raises for a type it does not let apps write.
- react-native-health's JavaScript side, and its observers.
