# exact-apple-health

Apple Health (HealthKit) for apps built with [Exact](https://github.com/expo/exact): totals, samples, sleep, workouts, routes, changes and writes, with typed units and errors. The same names work on Exact 2 and Exact 3.

This is **not** an official Expo or Apple package. iOS only, iOS 17 or later.

> **Tested in iOS simulators only. It has not run on a real iPhone yet.**
>
> **Exact 3 needs a signing fix first.** Exact 3 does not sign apps for HealthKit yet ([expo/exact#7525](https://github.com/expo/exact/issues/7525)), so every Health request fails there unless you sign the app yourself. Exact 2 works as it is.

- [docs/API.md](docs/API.md) has every name, value and rule.
- [docs/PARITY.md](docs/PARITY.md) compares it with react-native-health, row by row, and names the check behind each row.

## Exact 2

It is not on npm. Pack it from a checkout and install the tarball in your app:

```sh
# in the checkout
bun pm pack --destination /path/to/your-app
# in your app
bun add ./exact-apple-health-0.1.0.tgz
```

A path dependency also installs with `bun add`, but no app was built that way.

Add the grants to `app.ts`. Leave out the second line if the app does not write.

```ts
export const grants = 'device.health-read purpose.health\ndevice.health-write purpose.healthWrite';
```

Add your own sentences to `strings/en.json`:

```json
{
  "purpose.health": "Why the app reads health data.",
  "purpose.healthWrite": "Why the app saves health data."
}
```

Write a full sentence for each. HealthKit ends the app when the text is only a word like "Probe".

The build signs the HealthKit entitlement from the grant.

Contract:

```
use healthStatus, requestHealthAuthorization, healthStatistics, HealthStatus, HealthStatistics from "exact-apple-health"

component Today
  resource health = healthStatus(read=["steps", "sleep"]) as shape HealthStatus else empty()
  resource steps = healthStatistics(type="steps", date="2026-10-12", zone="Europe/Paris") as shape HealthStatistics else empty()
  mutation asked as shape HealthStatus
  action ask
    send asked = requestHealthAuthorization(read=["steps", "sleep"])
  view
    column gap=8
      text `${health.available} ${health.state}`
      text steps.buckets.map(b => match b.value { case some(v) => `${v}`, case none => "no data" }).join("")
      match failure(steps)
        case some(f)
          text f.message
        case none
          text ""
      button press=ask
        text "Connect Health"
```

TypeScript:

```ts
import { healthStatistics, healthSleep, healthChanges } from 'exact-apple-health';

export const grants = 'device.health-read purpose.health';

export async function day(date: string, zone: string) {
  const protein = await healthStatistics({ type: 'protein', date, zone });
  const caffeine = await healthStatistics({ type: 'caffeine', date, zone, unit: 'mg' });
  const night = await healthSleep({ date, zone });
  return {
    proteinGrams: protein.buckets[0].value,       // null is no data, 0 is zero
    caffeineMg: caffeine.buckets[0].value,
    asleepMinutes: night.sessions.map((s) => s.asleepMinutes),
  };
}
```

HealthKit never says whether a read was allowed. No data can mean refused, never recorded or not synced yet. Do not show "permission denied" for an empty read.

## Exact 3

```sh
sh exact3/install.sh <your app folder>
```

It copies the module to `modules/health` and prints what to add to `app.json`.

**Signing gap:** Exact 3 main does not sign `com.apple.developer.healthkit` for a module ([expo/exact#7525](https://github.com/expo/exact/issues/7525)). You must sign the app with that entitlement yourself. Without it every HealthKit request fails.

Contract:

```
use { requestHealthAuthorization, healthChanged, HealthStatus, HealthNotice } from "local/health"

component App:
  mutation asked as shape HealthStatus
  resource changed = healthChanged() as shape HealthNotice else empty()
  action ask:
    send asked = requestHealthAuthorization(read=["steps", "sleep"])
```

TypeScript. Every key is required; pass `null` for the ones you do not use.

```ts
import { healthStatistics } from "local/health"

export async function steps(date: string, zone: string): Promise<string> {
  const day = await healthStatistics({
    type: "steps", date, zone,
    start: null, end: null, interval: null, unit: null, includeManual: null,
  })
  if (day.status !== "ok") return day.message ?? day.status
  const value = day.buckets[0].value
  return value === null ? "no data" : String(value)
}
```

## What was tested

| What | Where | Result |
|---|---|---|
| Unit tests (`swift test`), against a fake store | macOS | 130 pass |
| [Store check](storecheck/README.md): the Swift core against the real Health store, next to react-native-health | iOS 26.5 simulator | 1127 pass, 0 fail, 30 skipped |
| Store check | iOS 27.1 simulator | 1144 pass, 0 fail, 25 skipped |
| [Exact 2 example](example/exact2/E2E.md), everything allowed | iOS 26.5 simulator | 130 pass, 0 fail |
| Exact 2 example, everything refused | iOS 26.5 simulator | 31 pass, 0 fail, 80 skipped |
| [Exact 3 example](example/exact3/README.md), everything allowed, built with an Exact checkout changed to sign HealthKit | iOS 27.1 simulator | 68 pass, 0 fail |
| Exact 3 example, everything refused, same build | iOS 27.1 simulator | 33 pass, 0 fail, 34 skipped |
| [Store check with a second app](storecheck/README.md#with-a-second-app): totals, sleep, food, workouts and deletes of two sources | iOS 26.5 and 27.1 simulators | 46 pass, 0 fail on each |
| What the second app added and deleted | iOS 26.5 and 27.1 simulators | 9 pass, 0 fail on each |
| Some types refused | iOS 26.5 and 27.1 simulators | 12 pass, 0 fail on each |
| A limited window, `since` | iOS 27.1 simulator | 21 pass, 0 fail |

A skipped check is one that could not run there. Its report says why. The store checks run the Swift core alone, not an Exact app.

## Not tested

- Any real iPhone or Apple Watch.
- iOS 17 to 26.4.
- Exact 3 on iOS 26.5.
- A limited window, or allowing only some types, in an Exact app.
- Seeing a change arrive through live reads on Exact 2. On Exact 3 `healthChanged` named a new weight.
- Watching any type but weight.
- Reading a birth date, sex or blood type that is set.
- Deleting blood glucose, carbohydrates or insulin with this package, and saving most nutrients as parts of a food.

[docs/PARITY.md](docs/PARITY.md) lists each row that is built but not proved.

## Needs a real iPhone

A simulator cannot show these.

- Apple Watch data.
- Phone and watch steps counted once, as in the Health app.
- Changes that arrive from a watch or another app in the background.
- Locked data, and a device policy that blocks Health.
- Signing for a phone.
- ECG voltages.
- The numbers of the activity rings.
- Stand time and exercise time, which no app may write. The same holds for stand hours, walking heart rate average and NikeFuel.

## Not supported

- Clinical records.
- Waking a closed app. There is no background delivery; call `healthChanges` when the app opens.
- Android.

## Known Apple bug

The permission sheet on iOS 26.5 leaves out blood pressure and reports no error ([Apple forum](https://developer.apple.com/forums/thread/825866)). A person can turn it on in the Health app. iOS 27.1 offers it again.

## Run the tests

```sh
swift test
```

The store check needs a simulator of its own, because it refuses to run when Health holds another app's data. Build it with `storecheck/build.sh`, then follow [storecheck/README.md](storecheck/README.md). The build downloads react-native-health from npm.

The Exact 2 example needs a checkout of Exact, branch `exact2-release`:

```sh
export EXACT=/path/to/your/exact
cd example/exact2
bun run package
bun "$EXACT/scripts/exact.mjs" new . --update
bun exact.mjs ios --run --sim "<simulator name or udid>"
```

See [example/exact2/README.md](example/exact2/README.md) and [E2E.md](example/exact2/E2E.md).

## Credits and licence

[react-native-health](https://github.com/agencyenterprise/react-native-health) (MIT) is the reference for parity. No code from it was copied. The store check downloads it and compiles it unchanged, to compare answers.

The names `healthStatus`, `requestHealthAuthorization`, `healthStatistics` and `healthWorkouts` follow `@exact/health`, part of Exact.

MIT. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
