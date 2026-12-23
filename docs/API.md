# API

Apple Health for Exact. One set of names on both lines: the package `exact-apple-health` on Exact 2, and the module `local/health` on Exact 3.

## How this relates to @exact/health

**What @exact/health does today.** Exact 2 ships `@exact/health` with four names: `healthStatus`, `requestHealthAuthorization`, `healthStatistics` and `healthWorkouts`. It reads steps, distance, active energy and workouts, on Apple and Android. It does not write. `apple.quantityType` lets a caller name another HealthKit quantity, but the permission request only takes the four types. Exact 3 has no health package and tells you to build a module in your app.

**What this adds.** 75 quantities with checked units, sleep, mindful minutes, stand hours, blood pressure, food, ECG, heartbeat series, activity rings, workout routes and profile facts. Changes since an anchor, with deletions. Writes and deletes. The same API on Exact 3.

**How the two relate.** This is a separate package on Apple only. The four names keep their meaning, so a caller of `@exact/health` can usually change the import. The differences are:

| Where | @exact/health | Here | Why |
|---|---|---|---|
| `healthStatus` | `read` may be `granted` or `denied` | `read` is `prompt` or `unknown` | HealthKit never says whether a read was allowed |
| `healthStatus` | types only | adds `writes` | write access can be known |
| `healthStatistics` | `start`, `end`, `interval` required | also `date` and `zone`; `interval` may be left out | one total for a local day |
| `healthStatistics` | sum unless told otherwise | average for quantities that cannot be summed | a sum of heart rates raises an exception in HealthKit |
| `healthStatistics` | no `type` means steps | `type` or `apple.quantityType` is required | a missing type is a mistake, not steps |
| `apple.quantityType` | any identifier | an identifier in the table below | only those can be asked for |
| `healthWorkouts` | six activity names, the rest `other` | every HealthKit activity name | nothing is lost |
| `healthWorkouts` | a cursor is stale once its workout is deleted | it still works | the cursor holds a place, not a row |
| Android fields | present | absent | not built here |

Names are neutral, with Apple-only words under `apple`, so another provider could sit behind the same API. If `@exact/health` grows to cover this, moving back should be a change of import.

## The three answers

| You see | It means |
|---|---|
| a failure with the word `unavailable` | this device has no Health store |
| `none` for a value, or an empty list | no data is visible to your app |
| `0` | a recorded zero |

"No data" never says why. HealthKit does not tell an app that a read was refused, so refused, never recorded and not synced yet look the same. Do not show "permission denied" for an empty read.

## Permissions

```
healthStatus(read, write?) -> HealthStatus
requestHealthAuthorization(read, write?) -> HealthStatus
```

`healthStatus` never shows anything. `requestHealthAuthorization` shows Apple's sheet when there is something new to ask, then answers with the new status. Requests take turns: one made while another is open waits until about a second after that one was answered, because HealthKit would never answer it.

**Blood pressure on iOS 26.5.** Apple's sheet leaves blood pressure out and reports no error ([Apple forum](https://developer.apple.com/forums/thread/825866)). The status then stays `prompt`. A person can turn it on in the Health app. iOS 27.1 offers it again.

`HealthStatus`:

| Field | Meaning |
|---|---|
| `available` | false when the device has no Health store. The call still answers, with empty lists |
| `state` | `prompt` if any type asked about has not been asked for, else `unknown` |
| `types[]` | `type`, `read`, `since`, `complete` for each `read` type |
| `writes[]` | `type`, `write` for each `write` type |
| `apple.requestStatus` | `shouldRequest`, `unnecessary` or `unknown` (Exact 2) |

- `read` is `prompt` (asking would show the sheet) or `unknown` (already asked, or HealthKit could not say). It is never `granted`.
- `write` is `prompt`, `granted` or `denied`. This one is real.
- `since` is the start of a limited window, on iOS 27 with a build made with the iOS 27.1 SDK. `none` means no known limit.
- `complete` is always false on iOS. We cannot know that you see everything.
- A finished request does not mean access was given.
- `bloodPressure` asks for systolic and diastolic. For `food`, ask for the nutrients you want.
- On Exact 3 `requestHealthAuthorization` runs from a press in Contract. TypeScript cannot call it.

A read of a type that was never asked for fails with `requestHealthAuthorization`. `food` fails so only when neither a nutrient nor `dietaryEnergy` was ever asked for, and `healthProfile` only when none of its three facts was.

## Days, ranges and zones

`healthStatistics`, `healthSamples`, `healthSleep` and `healthWorkouts` take a range in one of two ways:

- `start` and `end`, in ms since 1970. `end` is not included.
- `date`, a local day as `YYYY-MM-DD`.

`zone` is an IANA name such as `Europe/Paris`. Without it the device's zone is used. Answers say which zone was used.

- A day runs from its first moment to the first moment of the next date in that zone. It is 23 or 25 hours long when clocks change. Where midnight is skipped, the day starts at the first moment that exists.
- `healthSamples` may leave out `start`, `end` or both. The others need a whole range.
- Mixing `date` with `start` or `end`, a date that does not exist, or an unknown zone is `invalid`.
- Travel does not move old data. The zone you pass decides the day. A sample's own `zone` says where it was recorded, when the source wrote that down.

## Totals and averages

```
healthStatistics(type, start, end | date, zone?, interval?, unit?, includeManual?) -> HealthStatistics
```

`HealthStatistics` is `type`, `unit`, `zone`, `since`, `complete` and `buckets[]`. A bucket is `start`, `end`, `value`, `min`, `max`, `latest`.

- `interval` is `PT15M`, `PT30M`, `PT1H`, `P1D`, `P1W` or `P1M`. Leave it out for one bucket over the whole range.
- `value` is the sum for quantities that add up (steps, energy, protein) and the average for the rest (heart rate, weight). `min`, `max` and `latest` are filled only for the rest.
- HealthKit merges sources here, so one walk recorded by two sources is not counted twice. **Use this for totals. Do not add up raw samples.**
- For quantities that add up, it merges by quarter hours of the clock. In a quarter where the source it prefers recorded anything, the other sources are left out. So 200 mL of water from one app and 300 mL from another in the same quarter count as one of the two. If people log food or water in more than one app, read `healthSamples`: it has every entry with its source. Seen in simulators with steps, active energy and water from two apps.
- Every bucket is present. An empty one has `value` none. With `date` and no `interval` there is always exactly one bucket, so `buckets[0]` is safe to read once the call has succeeded.
- The average is HealthKit's own. HealthKit weights heart rate, resting heart rate and walking heart rate by time, according to its headers, so it can differ from the plain mean of the samples. In the simulator, three heart rate readings of one moment each gave the plain mean. For a plain mean, read `healthSamples`.
- `latest` has no time with it. When you need the time, use `healthSamples` with `order: "newest", limit: 1`.
- Bucket edges are ours and HealthKit is asked for those edges. It splits a sample that crosses an edge by time: 200 steps from 15 minutes before to 5 minutes after give 150 and 50. If a range is not a whole number of seconds, the last edge is asked for rounded up to the next second. Edge n is `start` plus n units, so months from 31 January give 28 or 29 February, 31 March, 30 April. The last bucket stops at `end`.
- For several local days, pass the first day's start and the last day's end with `interval: "P1D"`. A `date` answer's one bucket gives you that day's `start` and `end`.
- `P1D` and longer follow the calendar in `zone`. The shorter ones are fixed lengths of time.
- At most 400 buckets, else `too-large`.
- `includeManual: false` leaves out what a source marked as typed in by hand. The default counts everything.
- `mindfulMinutes` joins overlapping sessions first, so two apps recording one session count once. `standHours` counts hours with standing. Hours recorded as idle give 0, and no records give none.
- In a limited window, what ended before `since` is not counted, not even what your own app saved, though `healthSamples` still gives you that. A bucket that `since` cuts is a partial total. A sample that crosses `since` counts whole in it.
- Exact 2 also takes `apple.quantityType`, `apple.unit` and `apple.statistics` as `@exact/health` does. `apple.quantityType` is HealthKit's identifier, such as `HKQuantityTypeIdentifierHeartRate`. It wins over `type`, and the answer's `type` repeats it. `apple.statistics` picks what `value` holds: quantities that add up take only `cumulativeSum`, and one that does not fit the quantity is `invalid`. So is giving `unit` and a different `apple.unit`.

## Samples

```
healthSamples(type, start?, end? | date?, zone?, order?, limit?, after?, unit?, includeManual?, metadata?) -> HealthSamplePage
```

`HealthSamplePage` is `type`, `unit`, `start`, `end`, `zone`, `samples[]`, `next`, `since`, `complete`.

| `HealthSample` field | Meaning |
|---|---|
| `id` | HealthKit's id |
| `start`, `end` | ms since 1970, never clipped to the range |
| `value` | the number in the page's `unit`, none where the type has no number |
| `category` | one word that qualifies the sample, see the table below |
| `name` | the food's name |
| `parts[]` | `type`, `value`, `unit` for blood pressure and food. A food part is a nutrient or `dietaryEnergy` |
| `zone` | where it was recorded, if the source said |
| `manual` | true if the source marked it as typed in |
| `source` | the name of the app or device |
| `syncId` | the writer's own id, if it gave one |
| `metadata[]` | `key`, `value` as text, only with `metadata: true`. Dates are ms since 1970, true and false are 1 and 0, quantities are as HealthKit prints them |
| `apple` | `sourceBundleId`, and `device` such as `Watch7,1` |

- Without `start` or `end` that side is open. The latest value is `order: "newest", limit: 1`.
- A sample is included if any part of it is in the range. One that crosses midnight is in both days, whole.
- Two sources give two sets of samples. They are not merged.
- `food` has only the parts you may read. A food with none of them is not listed.
- `order` is `oldest` (default) or `newest`, by start.
- `limit` is 1 to 1000, 100 by default. A page may be shorter than `limit` to stay small. Only `next` tells you whether there is more.

| Type | `value` | `category` |
|---|---|---|
| any quantity | in `unit` | `bloodGlucose`: `beforeMeal`, `afterMeal`. `insulin`: `basal`, `bolus`. Else none |
| `mindfulMinutes` | length in minutes | none |
| `standHours` | 1 or 0 | `stood`, `idle` |
| `sleep` | none | `inBed`, `awake`, `core`, `deep`, `rem`, `unspecified` |
| `bloodPressure` | none | none. `parts` has both numbers in mmHg |
| `food` | none | none. `parts` has the nutrients |
| `electrocardiogram` | average heart rate, count/min | `sinusRhythm`, `atrialFibrillation`, `inconclusiveLowHeartRate`, `inconclusiveHighHeartRate`, `inconclusivePoorReading`, `inconclusiveOther`, `unrecognized` |
| `heartbeat` | number of beats | none |

## Sleep

```
healthSleep(start, end | date, zone?, gapMinutes?, sourceBundleId?) -> HealthSleep
```

This is a layer on top of the raw samples. For the samples themselves, with their stage, source, start and end, use `healthSamples` with type `sleep`. Use that when you need your own rules, or must match figures another app already shows.

Whole sessions, never cut at midnight. A session belongs to the local date on which it **ends**, so `date` gives you the night you woke up from, plus naps that ended that day. With `start` and `end` you get the sessions that end in the range. At most 31 days, else `too-large`.

| `HealthSleepSession` field | Meaning |
|---|---|
| `date` | the local date of `end` in the answer's zone |
| `start`, `end` | first asleep to last asleep |
| `asleepMinutes` | core, deep, REM and unspecified together |
| `awakeMinutes` | recorded as awake between `start` and `end`, none if the source recorded neither stages nor awake |
| `coreMinutes`, `deepMinutes`, `remMinutes` | none if the source recorded no stages |
| `unspecifiedMinutes` | asleep with no stage |
| `inBedMinutes` | none if nothing recorded it |
| `stages[]` | `stage`, `start`, `end`, in order, not overlapping |
| `zone`, `source`, `apple` | from the samples used |

- A break of more than `gapMinutes` with neither sleep nor awake time recorded by that source starts a new session. Time in bed does not bridge a break. The default is 60, and 0 to 720 is allowed.
- `sourceBundleId` uses only that source, for time in bed too. It is the `apple.sourceBundleId` of a sample. If that source recorded nothing, `sessions` is empty.
- Without `sourceBundleId`, each session uses one source. Where sources overlap, one with stages wins if it saw at least three quarters of the longest one's sleep. Otherwise the longest wins. What only the losing source saw is left out.
- Every minute is counted once. Where samples of one source overlap, awake wins, then deep, REM, core, unspecified.
- Time in bed that spans two sessions counts on the one it overlaps most.
- A night that a limited window's `since` cuts can be shorter than it was.
- If there is only time in bed, `start` and `end` are the time in bed and `asleepMinutes` is none. We do not call that sleep.
- Minutes are real elapsed time, so the night the clocks go back can be longer than the clock suggests.
- The 60 minutes and the three quarters are this package's rules, not Apple's.

## Workouts

```
healthWorkouts(start, end | date, zone?, order?, limit?, after?, includeManual?, metadata?) -> HealthWorkoutPage
healthRoute(id, limit?, after?) -> HealthRoute
```

- You get workouts that **start** in the range, so each is in one day only.
- `duration` is seconds without pauses. `distance` is metres. `energy` is active kilocalories. The page repeats this as `durationUnit`, `distanceUnit` and `energyUnit`.
- `distance` and `energy` come from the workout's statistics, or its saved total when it has none. `none` means not recorded. For `swimBikeRun` only the saved total is used, since its legs are different distances. They belong to the workout, so you get them even when `activeEnergy` or `distance` was refused or never asked for.
- `activity` is HealthKit's name in lower camel case, `other` for one this version does not know. `apple.activityType` has the number then.
- `events[]` is `type`, `start`, `end`. Types are `pause`, `resume`, `lap`, `marker`, `motionPaused`, `motionResumed`, `segment`, `pauseOrResumeRequest`.
- Also `indoor`, `zone`, `manual`, `source`, `syncId`, `metadata`, `apple.sourceBundleId`, `apple.device`.
- `limit` is 1 to 500, 50 by default. Each page asks HealthKit only for that page.

`healthRoute` takes a workout's `id` and gives `points[]`: `at` (ms), `part` (a workout can have several routes), `latitude`, `longitude`, `altitudeMeters`, `horizontalAccuracyMeters`, `verticalAccuracyMeters`, `metersPerSecond`, `courseDegrees`. A value the sensor marked as not valid is none, and a point without a valid position is left out. It needs `workouts` and `workoutRoutes`. `limit` is 1 to 2000, 1000 by default.

## Changes

```
healthChanges(type, after?, start?, limit?, unit?, metadata?) -> HealthChanges
```

New and deleted data since last time, for one type. This is the one to use for sync.

1. Call without `after`. Give `start` if you do not want all history.
2. Apply `samples` or `workouts`, then `deleted`.
3. Store `next` together with your data. If `more` is true, call again with `after: next`.
4. Later, call with the stored `next`.

- `next` is opaque and belongs to this app on this device. Keep it as text. Do not carry it to another device: in the simulator, HealthKit accepted an anchor that its store never gave out, and answered with nothing instead of `cursor-stale`.
- You get data with any part at or after `start`, or for `workouts` the ones that start at or after it. `start` is remembered inside `next`. Giving both `after` and `start` is `invalid`.
- `deleted` may name ids you never saw. Ignore those.
- `cursor-stale` means `next` cannot be used: damaged, for another type, or refused by HealthKit. Start again without `after`.
- `limit` is 1 to 500, 100 by default, and counts deletions too.

## ECG and heartbeats

```
healthSeries(type, id, limit?, after?) -> HealthSeries
```

`type` is `electrocardiogram` or `heartbeat`, `id` a sample's id. `points[]` is `atSeconds` from the start, `volts` (ECG only) and `gap` (true when beats were missed before this one). `samplingHertz` is for ECG. `limit` is 1 to 2000, 1000 by default. An ECG of 30 seconds sampled 512 times a second is 15,360 points, or 8 pages at the largest limit.

## Rings and profile

```
healthActivityRings(fromDate, toDate) -> HealthActivityRings
healthProfile() -> HealthProfile
```

- `days[]` has `date`, `activeEnergyKcal`, `activeEnergyGoalKcal`, `exerciseMinutes`, `exerciseGoalMinutes`, `standHours`, `standGoalHours`, `moveMinutes` and `moveGoalMinutes`, `moveMode` (`activeEnergy` or `moveTime`) and `paused`. Both dates are included, up to 366 days. A day without a summary is left out. Days are Apple's own, so there is no zone.
- `healthProfile` has `birthDate` (`YYYY-MM-DD`), `sex` (`female`, `male`, `other`) and `bloodType` (`A+` to `O-`). None means not set or not readable. We cannot tell which.

## Writing

```
saveHealthSamples(samples) -> HealthSaved
saveHealthWorkout(activity, start, end, energy?, distance?, indoor?, zone?, manual?, syncId?, syncVersion?, metadata?) -> HealthSavedWorkout
deleteHealthSamples(type, ids) -> HealthDeleted
```

A sample to save has `type`, `start`, and, only where they apply, `end`, `value`, `unit`, `category`, `name`, `parts`, `zone`, `manual`, `syncId`, `syncVersion`, `metadata`.

- Up to 200 samples per call. All are saved or none.
- **A `value` always needs a `unit`.** There is no default when writing.
- `end` defaults to `start`. `mindfulMinutes` and `sleep` need a real `end` and take no `value`.
- `insulin` needs `category` `basal` or `bolus`. `sleep` needs a stage.
- `bloodPressure` needs both `parts`. `food` needs `name` and at least one part.
- Set `manual: true` when a person typed the number in.
- Give `syncId` and `syncVersion` for anything you may send twice. HealthKit replaces your earlier sample with the same id when the version is the same or higher. A lower version changes nothing, and the save still answers an id. `syncVersion` is a whole number. Give both or neither.
- A sample that is longer or shorter than HealthKit allows for its type is `invalid`.
- `metadata` takes your own keys with text values. Keys that start with `HK` are refused, because the fields above cover the ones that matter.
- `energy` is kcal, `distance` is metres. `distance` is for walking, running, hiking, cycling, hand cycling and swimming. For others it is `invalid`, since we have no matching distance type to save it as.
- `saveHealthWorkout` may answer with `id` none. The workout was saved, but the phone was locked and HealthKit gave no id.
- `deleteHealthSamples` only deletes what your app saved. Deleting blood pressure or food also deletes its parts, and deleting a workout deletes the energy and distance saved with it.

## Limits

Answers stay under about 512 KB. Exact 2 refuses anything over 1 MiB, so a page ends early instead.

| Name | Limit |
|---|---|
| `healthStatistics` | 400 buckets |
| `healthSamples` | 1000 a page |
| `healthWorkouts`, `healthChanges` | 500 a page |
| `healthRoute`, `healthSeries` | 2000 a page |
| `healthSleep` | 31 days |
| `healthActivityRings` | 366 days |
| `saveHealthSamples`, `deleteHealthSamples` | 200 a call |

A `limit` outside its range is moved to the nearest one allowed.

`healthSleep` reads at most 20,000 sleep samples, and `healthStatistics` at most 100,000 entries of `mindfulMinutes` or `standHours`. Past that the answer is `too-large`.

### Cursors

- `after` that is `null`, `none` or left out means the first page. In TypeScript on Exact 2 the type is `string | undefined`, so write `after ?? undefined` for a stored `null`.
- `next` none means the last page (in `healthChanges`, look at `more`).
- Keep the other options the same while paging.
- `healthSamples` and `healthWorkouts` cursors hold a place in time. Deleting the last row you saw does no harm. Something added before that place is not seen, so use `healthChanges` for sync.
- A damaged cursor, or one from another name, type or order, is `cursor-stale`.

## Errors

The same word on both lines.

| Word | Exact 2 name | When |
|---|---|---|
| `unavailable` | `NotSupportedError` | no Health store here |
| `requestHealthAuthorization` | `NotAllowedError` | this type was never asked for |
| `denied` | `NotAllowedError` | writing was refused. Never used for a read |
| `restricted` | `NotAllowedError` | a device policy blocks Health |
| `locked` | `NotReadableError` | the phone is locked. Try again after unlock |
| `invalid` | `TypeError` | a bad argument: type, unit, date, zone, range |
| `too-large` | `RangeError` | over a limit above |
| `not-found` | `NotFoundError` | no such workout or sample is visible to you |
| `cursor-stale` | `InvalidStateError` | start again without `after` |
| `cancelled` | `AbortError` | the call was let go. A write may still have been saved |
| `failed` | `NotReadableError` for reads, `OperationError` for writes | anything else |

**Exact 2** fails the call. `message` starts with the word, then says more. For `requestHealthAuthorization` and `cursor-stale` it is only the word, as in `@exact/health`. In TypeScript `error.code` is the name and `error.apple.status` the bare word. In Contract use `failure(x)`.

**Exact 3** always answers. `status` is `ok` or the word, `message` says more, lists are empty, values none and `available` false. Look at `status` first. This is because Exact 3 does not pass a module's own error codes to the app.

An app can also be refused by Exact before we are called, for example when a grant is missing.

## Watching for changes

- **Exact 2.** The reads are live, except `healthRoute` and `healthSeries`. While one is on screen, it is asked again when Health changes, at most four times a second, and when the app returns to the front. HealthKit reports no changes for `healthActivityRings` and `healthProfile`: rings are asked again when anything else being watched changes, and both when the app returns to the front.
- **Exact 3.** `healthChanged` is a stream in Contract. It names a `type` you have read since the app opened. Read again when it speaks. The first notice for a type can come without a change.
- **In the background: not yet.** HealthKit can wake an app, but the app has to set up its own observer each time it launches, and neither line gives a package or module a place to do that. We offer no switch that would look as if it worked. Call `healthChanges` when the app opens.

## Threads and cancelling

HealthKit work and mapping run off the main thread. On Exact 3 a call that is let go stops its query. On Exact 2 a write can be let go. A read cannot, which is why every read has a limit.

## Examples

### Exact 2, Contract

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

### Exact 2, TypeScript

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

export async function newWorkouts(after: string | null) {
  try {
    return await healthChanges({ type: 'workouts', after: after ?? undefined });
  } catch (e) {
    const status = (e as { apple?: { status?: string } }).apple?.status;
    if (status !== 'cursor-stale') throw e;
    return await healthChanges({ type: 'workouts' });
  }
}
```

### Exact 3, Contract

```
use { requestHealthAuthorization, healthChanged, HealthStatus, HealthNotice } from "local/health"

component App:
  mutation asked as shape HealthStatus
  resource changed = healthChanged() as shape HealthNotice else empty()
  action ask:
    send asked = requestHealthAuthorization(read=["steps", "sleep"])
```

Leave out an optional argument you do not use; `write=none` does not compile. A read cannot be a `resource`: send it from a `mutation`, or call it from `app.ts`.

### Exact 3, TypeScript

Every key is required. Pass `null` for the ones you do not use.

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

## Setup

**Exact 2.** Add the grant lines to `app.ts`: `device.health-read` and, to write, `device.health-write`, each with its purpose text. The build signs the HealthKit entitlement for them. If one file uses both this package and `@exact/health`, rename one set with `as`.

**Exact 3.** Add `local/health` to `packages`, both grants to `grants`, and `NSHealthShareUsageDescription` and `NSHealthUpdateUsageDescription` to `apple.permissions` in `app.json`. A module has one set of grants, so an app that only reads must approve writing too, or delete the three write lines and `requires device.health-write` from its copy of `module.contract`, and `ios/Writes.swift`. Exact 3 does not sign the HealthKit entitlement for a module yet, so you must sign the app with it yourself. Set the app's minimum to iOS 17.

## Types and units

The canonical unit is HealthKit's own, with two exceptions: rates are per minute, not per second, and shares are `percent`, 0 to 100. Every answer names its unit. Pass `unit` to get another from the same row.

- `percent` is 0 to 100. `fraction` is 0 to 1. HealthKit writes 0 to 1 as `%`, which is easy to misread, so `%` is refused.
- An unknown unit, or one that does not fit the type, is `invalid`. It never crashes the app and never falls back to another unit.
- `mmol/L` is for glucose only. `calorie` is refused: a small calorie is a thousandth of a kilocalorie. Use `kcal`.
- `standTime` is minutes on your feet. `standHours` is how many hours had some standing, as in the Stand ring. They are not the same number.
- `distance` is walking and running.

You can ask for and read every type here. Save says whether you can also write it.

| Type | Unit | Also | Bucket value | Save |
|---|---|---|---|---|
| `steps` | `count` |  | sum | yes |
| `distance` | `m` | `km` `cm` `in` `ft` `mi` | sum | yes |
| `activeEnergy` | `kcal` | `kJ` `J` | sum | yes |
| `basalEnergy` | `kcal` | `kJ` `J` | sum | yes |
| `distanceCycling` | `m` | `km` `cm` `in` `ft` `mi` | sum | yes |
| `distanceSwimming` | `m` | `km` `cm` `in` `ft` `mi` | sum | yes |
| `flightsClimbed` | `count` |  | sum | yes |
| `exerciseTime` | `min` | `s` `ms` `hr` | sum | no |
| `standTime` | `min` | `s` `ms` `hr` | sum | no |
| `nikeFuel` | `count` |  | sum | no |
| `runningSpeed` | `m/s` | `km/hr` `mi/hr` | average | yes |
| `runningPower` | `W` |  | average | yes |
| `runningStrideLength` | `m` | `km` `cm` `in` `ft` `mi` | average | yes |
| `runningVerticalOscillation` | `cm` | `m` `km` `in` `ft` `mi` | average | yes |
| `runningGroundContactTime` | `ms` | `min` `s` `hr` | average | yes |
| `heartRate` | `count/min` | `count/s` | average | yes |
| `restingHeartRate` | `count/min` | `count/s` | average | no |
| `walkingHeartRateAverage` | `count/min` | `count/s` | average | no |
| `heartRateVariability` | `ms` | `min` `s` `hr` | average | no |
| `vo2Max` | `ml/(kg*min)` |  | average | no |
| `bodyTemperature` | `degC` | `degF` | average | yes |
| `respiratoryRate` | `count/min` | `count/s` | average | no |
| `oxygenSaturation` | `percent` | `fraction` | average | no |
| `bloodGlucose` | `mg/dL` | `mmol/L` | average | yes |
| `insulin` | `IU` |  | sum | yes |
| `peakFlow` | `L/min` |  | average | yes |
| `bloodAlcohol` | `percent` | `fraction` | average | yes |
| `environmentalAudio` | `dBASPL` |  | average | no |
| `headphoneAudio` | `dBASPL` |  | average | no |
| `bloodPressureSystolic` | `mmHg` | `kPa` | average | in `bloodPressure` |
| `bloodPressureDiastolic` | `mmHg` | `kPa` | average | in `bloodPressure` |
| `weight` | `kg` | `g` `mg` `mcg` `lb` `oz` `st` | average | yes |
| `height` | `m` | `km` `cm` `in` `ft` `mi` | average | yes |
| `bmi` | `count` |  | average | yes |
| `bodyFat` | `percent` | `fraction` | average | yes |
| `leanBodyMass` | `kg` | `g` `mg` `mcg` `lb` `oz` `st` | average | yes |
| `waistCircumference` | `m` | `km` `cm` `in` `ft` `mi` | average | yes |
| `dietaryEnergy` | `kcal` | `kJ` `J` | sum | yes |
| `water` | `mL` | `L` `fl_oz_us` | sum | yes |
| Nutrients, listed below | `g` | `kg` `mg` `mcg` `lb` `oz` `st` | sum | yes |
| `mindfulMinutes` | `min` | `s` `ms` `hr` | sum | yes |
| `standHours` | `count` | | hours stood | no |

Nutrients: `biotin`, `caffeine`, `calcium`, `carbohydrates`, `chloride`, `cholesterol`, `copper`, `fatMonounsaturated`, `fatPolyunsaturated`, `fatSaturated`, `fatTotal`, `fiber`, `folate`, `iodine`, `iron`, `magnesium`, `manganese`, `molybdenum`, `niacin`, `pantothenicAcid`, `phosphorus`, `potassium`, `protein`, `riboflavin`, `selenium`, `sodium`, `sugar`, `thiamin`, `vitaminA`, `vitaminB6`, `vitaminB12`, `vitaminC`, `vitaminD`, `vitaminE`, `vitaminK`, `zinc`.

Food mass is always grams, as in HealthKit, so 95 mg of caffeine reads as 0.095. Pass `unit: "mg"` for milligrams.

Other types:

| Type | Ask to read | Read with | Save |
|---|---|---|---|
| `sleep` | yes | `healthSleep`, `healthSamples`, `healthChanges` | yes |
| `bloodPressure` | yes | `healthSamples`, `healthChanges` | yes |
| `food` | ask for its nutrients | `healthSamples`, `healthChanges` | yes, ask for its nutrients |
| `electrocardiogram` | yes | `healthSamples`, `healthSeries`, `healthChanges` | no |
| `heartbeat` | yes, asks for `heartRateVariability` too | `healthSamples`, `healthSeries`, `healthChanges` | no |
| `workouts` | yes | `healthWorkouts`, `healthChanges` | `saveHealthWorkout` |
| `workoutRoutes` | yes, asks for `workouts` too | `healthRoute` | no |
| `activityRings` | yes | `healthActivityRings` | no |
| `birthDate`, `sex`, `bloodType` | yes | `healthProfile` | no |

HealthKit does not let an app ask for `heartbeat` or `workoutRoutes` alone, so the module adds the type each belongs to and Apple's sheet lists both.

`bloodPressureSystolic` and `bloodPressureDiastolic` work in `healthStatistics`, `healthSamples` and `healthChanges`. Ask for them as `bloodPressure`.

Workout activities: `americanFootball`, `archery`, `australianFootball`, `badminton`, `barre`, `baseball`, `basketball`, `bowling`, `boxing`, `cardioDance`, `climbing`, `cooldown`, `coreTraining`, `cricket`, `crossCountrySkiing`, `crossTraining`, `curling`, `cycling`, `dance`, `danceInspiredTraining`, `discSports`, `downhillSkiing`, `elliptical`, `equestrianSports`, `fencing`, `fishing`, `fitnessGaming`, `flexibility`, `functionalStrengthTraining`, `golf`, `gymnastics`, `handball`, `handCycling`, `highIntensityIntervalTraining`, `hiking`, `hockey`, `hunting`, `jumpRope`, `kickboxing`, `lacrosse`, `martialArts`, `mindAndBody`, `mixedCardio`, `mixedMetabolicCardioTraining`, `paddleSports`, `pickleball`, `pilates`, `play`, `preparationAndRecovery`, `racquetball`, `rowing`, `rugby`, `running`, `sailing`, `skatingSports`, `snowboarding`, `snowSports`, `soccer`, `socialDance`, `softball`, `squash`, `stairClimbing`, `stairs`, `stepTraining`, `surfingSports`, `swimBikeRun`, `swimming`, `tableTennis`, `taiChi`, `tennis`, `trackAndField`, `traditionalStrengthTraining`, `transition`, `underwaterDiving`, `volleyball`, `walking`, `waterFitness`, `waterPolo`, `waterSports`, `wheelchairRunPace`, `wheelchairWalkPace`, `wrestling`, `yoga`, `other`.

## Coming from react-native-health

Compared with version 1.19.0. All 91 of its methods are listed.

| react-native-health | Here |
|---|---|
| `isAvailable` | `healthStatus(...).available` |
| `initHealthKit` | `requestHealthAuthorization` |
| `getAuthStatus` | `healthStatus`. Theirs reports write access for read types too. Ours says `unknown` |
| `getLatestWeight`, `getLatestHeight`, `getLatestWaistCircumference`, `getLatestPeakFlow`, `getLatestBmi`, `getLatestBodyFatPercentage`, `getLatestLeanBodyMass`, `getLatestBloodAlcoholContent` | `healthSamples` with `order: "newest", limit: 1` |
| `getWeightSamples`, `getHeightSamples`, `getWaistCircumferenceSamples`, `getPeakFlowSamples`, `getBmiSamples`, `getBodyFatPercentageSamples`, `getLeanBodyMassSamples`, `getBodyTemperatureSamples`, `getBloodAlcoholContentSamples` | `healthSamples` |
| `getHeartRateSamples`, `getRestingHeartRate`, `getRestingHeartRateSamples`, `getWalkingHeartRateAverage`, `getHeartRateVariabilitySamples`, `getVo2MaxSamples`, `getRespiratoryRateSamples`, `getOxygenSaturationSamples`, `getBloodPressureSamples`, `getBloodGlucoseSamples`, `getInsulinDeliverySamples`, `getEnvironmentalAudioExposure`, `getHeadphoneAudioExposure` | `healthSamples` |
| `getEnergyConsumedSamples`, `getProteinSamples`, `getFiberSamples`, `getTotalFatSamples`, `getCarbohydratesSamples`, `getWaterSamples` | `healthSamples` with `dietaryEnergy`, `protein`, `fiber`, `fatTotal`, `carbohydrates`, `water` |
| `getStepCount`, `getDistanceWalkingRunning`, `getDistanceCycling`, `getDistanceSwimming`, `getFlightsClimbed`, `getWater` | `healthStatistics` with `date` and `zone` |
| `getDailyStepCountSamples`, `getDailyDistanceWalkingRunningSamples`, `getDailyDistanceCyclingSamples`, `getDailyDistanceSwimmingSamples`, `getDailyFlightsClimbedSamples`, `getActiveEnergyBurned`, `getBasalEnergyBurned`, `getAppleExerciseTime`, `getAppleStandTime` | `healthStatistics` with an `interval`. Empty buckets are kept, with no value |
| `getSleepSamples` | `healthSleep`, or `healthSamples` for the raw stages |
| `getMindfulSession` | `healthSamples` or `healthStatistics` with `mindfulMinutes` |
| `getSamples` | `healthSamples` or `healthWorkouts` |
| `getAnchoredWorkouts` | `healthChanges` with `workouts`. It also reports deletions |
| `getWorkoutRouteSamples` | `healthRoute` |
| `getActivitySummary` | `healthActivityRings`. Rows have dates |
| `getHeartbeatSeriesSamples`, `getElectrocardiogramSamples` | `healthSamples` for the list, `healthSeries` for the points |
| `getBiologicalSex`, `getBloodType`, `getDateOfBirth` | `healthProfile`. No `age`, since it depends on the day you ask |
| `saveWeight`, `saveHeight`, `saveWaistCircumference`, `savePeakFlow`, `saveBmi`, `saveBodyFatPercentage`, `saveBodyTemperature`, `saveLeanBodyMass`, `saveSteps`, `saveWalkingRunningDistance`, `saveHeartRateSample`, `saveBloodAlcoholContent`, `saveWater`, `saveMindfulSession`, `saveFood`, `saveBloodGlucoseSample`, `saveCarbohydratesSample`, `saveInsulinDeliverySample` | `saveHealthSamples` |
| `saveWorkout` | `saveHealthWorkout` |
| `deleteBloodGlucoseSample`, `deleteCarbohydratesSample`, `deleteInsulinDeliverySample` | `deleteHealthSamples` |
| `initStepCountObserver`, `setObserver` | live reads on Exact 2, `healthChanged` on Exact 3 |
| `getClinicalRecords` | not possible yet. It needs an entitlement and a purpose text that neither line lets a package or module add |
| `getInfo` | left out. It returns the library's own name and author |

Changed on purpose, or left out:

- Dates are ms since 1970, not text.
- `limit` always has a maximum. Theirs has none by default.
- Shares are 0 to 100 everywhere. Theirs mixes 0 to 1 and 0 to 100.
- A range includes samples that began before it. Theirs drops them, which loses the start of a night.
- `period` in minutes becomes `interval`. Only the listed lengths exist.
- Units `day` and `calorie` are left out. Divide hours by 24, and use `kcal`.
- `distance` when saving a workout is refused where HealthKit has no matching type we support. Theirs stores any number.
- A food's meal goes in `metadata` under your own key. Theirs invents `HKFoodMeal`, which reads back in `metadata`.
- Writing a route is left out. Theirs asks for the permission but has no method.
- Its background observers are left out. See "Watching for changes".

## Where these facts come from

Read in source, not taken from memory. HealthKit headers from the iOS 26.5 and 27.1 SDKs: `HKTypeIdentifiers.h` (types, units, minimum iOS), `HKHealthStore.h` (permissions, limited windows, deleting), `HKDefines.h` (errors), `HKStatistics.h` (sum and average rules), `HKQuantity.h` (exceptions), `HKCategoryValues.h` (sleep), `HKMetadata.h` (sync ids, zones, manual entry), `HKWorkout.h`, `HKWorkoutBuilder.h`, `HKAnchoredObjectQuery.h`. Exact 2: `packages/health`. Exact 3: `modules/AUTHORING.md`. react-native-health 1.19.0: its native source.

All runs so far were in simulators, none on a real iPhone. [PARITY.md](PARITY.md) names the check behind each feature.

Not verified on a device yet:

- that HealthKit's totals count a phone and a watch once, as we rely on
- whether an older workout without statistics always has a saved total. In the simulator, a workout saved with totals the old way had statistics of its own
