# Store check

A small iOS app that runs AppleHealthCore against the real HealthKit store of a simulator. It is not part of the package.

It checks two things:

- **The package does what `docs/API.md` says.** The known samples are written with plain HealthKit calls in `app/Seed.swift`, with literal values, units, dates and zones, and read through `AppleHealth`. Then the reverse: saved through `AppleHealth`, read back with plain HealthKit calls.
- **Parity with react-native-health 1.19.0.** Its own Objective-C sources are compiled unchanged over a small shim of the React headers they import. Its methods and ours read the same samples. Both answers are compared with literals. Where `docs/API.md` says we differ on purpose, the difference itself is checked.

## Run it

You need Xcode with an iOS simulator on an Apple silicon Mac. Use a simulator of its own: the normal run refuses to start when Health holds data from another app.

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

**Ask** asks for everything. `-ask "steps sleep"` asks for some types only, through the package, for reading and for writing where the type can be saved. A comma starts a second request as soon as the first has answered: `-ask "sleep,steps"`. A plus sends both at once: `-ask "sleep+steps"`. The answer is shown as the status.

To be asked again, delete the app and install it. Apple clears the old answers a few seconds late, so open the app once, wait about ten seconds and launch it again before you ask.

## With a second app

HealthKit takes one app for one source, and an app always sees what it wrote itself. What happens between two sources, and what a person's choices on Apple's sheet hide, takes two apps. `build.sh other` builds the same program as **StoreCheck Other**, with the bundle id `dev.example.exactapplehealth.storecheck.other`, in `.build-other`.

```sh
storecheck/build.sh other
xcrun simctl install "Store check" storecheck/.build-other/StoreCheck.app
```

Open it once, press **Ask** and allow everything. After that each app is launched with `-other` and a word. The second app writes known sets (`app/Other.swift`), the first one reads them and writes its report (`app/OtherChecks.swift`).

| Second app | then the first app | What the first app checks |
|---|---|---|
| `-other write` | `-other check` | with everything allowed: totals, samples, sleep, mindful minutes, food and workouts of two apps, and that deleting the other app's samples deletes nothing |
| `-other change` | `-other changes` | after `check`: `healthChanges` has what the second app added and deleted |
| `-other write` | `-other partial` | with some types refused, see below |
| `-other recent` | `-other window` | on iOS 27 with "Past 30 Days and Future Data", see below |
| `-other clean` | `-other clean` | nothing, each app deletes what it saved. The normal run refuses to start before the second app has done this |

`partial` and `window` need a fresh install of the first app and their own answers on Apple's sheet:

- **`partial`**: launch with `-ask "steps workouts protein sugar weight activeEnergy"`. Turn on steps, workouts and protein, for reading and writing. Leave sugar, weight and active energy off.
- **`window`**: build with Xcode 27.1 (`DEVELOPER_DIR=/Applications/Xcode-27.1.app/Contents/Developer storecheck/build.sh`), since older SDKs do not have the date. Launch with `-ask "steps sleep weight workouts"`, turn everything on and choose the past 30 days. Then run `-other recent` within two hours and `-other window` on the same day in UTC.

What they show about HealthKit:

- **Totals take one app in each quarter of an hour.** HealthKit adds up by the quarter hours of the clock. Where the app it prefers recorded anything in a quarter, the other app's part of that quarter is left out, even for minutes that only the other app covers. It does not take the larger number. So one walk recorded twice counts once, but 200 mL of water logged in one app and 300 mL in another within the same quarter count as one of the two. Samples of one app that overlap are all added.
- Which app is preferred is not in the API. The report says which one it was.
- **A workout keeps its energy and distance** when those types are refused or were never asked for.
- **A food shows only the parts that are allowed.** A food without an allowed part is not there.
- **A limited window** starts 30 times 24 hours before the answer on Apple's sheet. What ends after that moment is visible, whole. The app's own older samples can still be read, but HealthKit leaves them out of totals.

Seen once on an iOS 27.1 simulator, after several runs: every call fails with "Missing com.apple.developer.healthkit entitlement" although the app has it. Health's own process had run out of open files. Restart the simulator.

## The report

`Documents/report.json` holds `finished`, `counts`, `groups`, `seconds`, `system` and `checks`. A check has a `name`, a `group`, a `result` (`pass`, `fail` or `skipped`), and what was `expected` and what we `got`.

`Documents/report.jsonl` gets each check as it happens. When the app dies during a run, the next launch adds a failed check that names the group, and writes `report.json` from what was kept.

- `recorded, not judged` marks a fact about HealthKit or react-native-health that nobody promises. It counts as a pass and is there to be read.
- `skipped` always says why.
- A group has a time limit. A method that never answers is reported and the run goes on.

By its source, react-native-health ends the app when asked for the latest peak flow and there is none. That is only tried with `-run YES -crashProbes YES`, after the report is complete. Launch the app once more to see the outcome.

## What it does not prove

- Anything that takes a real iPhone or a watch: merging a phone and a watch, locked data, device policies, background changes, ECG voltages and activity rings with numbers.
- Types that no app may write, such as stand time. The check sees that nothing recorded reads as nothing.
- In the normal run, a refused permission. Everything is allowed there, `-other partial` has the refusals.
- The Exact 2 and Exact 3 adapters. Only the Swift core is linked in.
- The package's own request as the first question of an install. The app asks first with plain HealthKit, to catch the exception HealthKit raises for a type it does not let apps write.
- react-native-health's JavaScript side, and its observers.
