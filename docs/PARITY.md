# Parity with react-native-health 1.19.0

Compared with [react-native-health](https://github.com/agencyenterprise/react-native-health) 1.19.0, commit `84d946aad6f2c3191998c04c84afc01e3f035b4c`, read from its source. Our names are in [API.md](API.md).

**179 of 295 rows are done.** 13 need a real iPhone, 68 are built but not proved, 8 are left out on purpose, 25 are not possible and 2 are skipped.

What was run, all in iOS simulators:

| Name in "Proved by" | What it is | Result |
|---|---|---|
| storecheck | [`storecheck/`](../storecheck/README.md): the Swift core and react-native-health's own Objective-C against the real HealthKit store | iOS 26.5: 1127 pass, 0 fail, 30 skipped. iOS 27.1: 1144 pass, 0 fail, 25 skipped |
| unit | `swift test`, against a fake store or with HealthKit objects made on a Mac | 130 pass |
| example | [`example/exact2/`](../example/exact2/E2E.md): the Exact 2 package in an app | iOS 26.5: 130 pass, 0 fail with everything allowed; 31 pass, 0 fail, 80 skipped with everything refused |
| example3 | [`example/exact3/`](../example/exact3/README.md): the Exact 3 module in an app, built with an Exact checkout changed to sign HealthKit | iOS 27.1: 68 pass, 0 fail with everything allowed; 33 pass, 0 fail, 34 skipped with everything refused |

A storecheck, example or example3 name is the name of a check in its report. Storecheck links only the Swift core, so its passes say nothing about the Exact 2 or Exact 3 adapters. The Exact 3 example calls every operation but not every type, so a row cites it only where nothing else covers the row. No row is proved on a real iPhone.

| Status | Meaning |
|---|---|
| done | built, and the named check passed. A unit test alone counts only where the store plays no part |
| done, differs | done, and the answer or the shape differs from theirs on purpose |
| built, needs a real iPhone | built, but a simulator cannot show it |
| built, not proved | built, and no check covers the whole row yet |
| different on purpose | left out by choice, nothing to check |
| not possible | Exact gives no way to do it today |
| skipped | no use on current iOS |

## Counts

| Group | done | done, differs | built, needs a real iPhone | built, not proved | different on purpose | not possible | skipped | rows |
|---|---|---|---|---|---|---|---|---|
| Authorization and status | 4 | 1 | 0 | 0 | 1 | 0 | 0 | 6 |
| Activity | 13 | 13 | 7 | 0 | 0 | 0 | 0 | 33 |
| Body | 18 | 1 | 0 | 0 | 0 | 0 | 0 | 19 |
| Vitals | 20 | 1 | 2 | 0 | 0 | 0 | 0 | 23 |
| Nutrition | 10 | 1 | 0 | 35 | 0 | 0 | 0 | 46 |
| Sleep | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 2 |
| Mindfulness | 2 | 0 | 0 | 0 | 0 | 0 | 0 | 2 |
| Workouts and routes | 1 | 3 | 0 | 2 | 0 | 0 | 0 | 6 |
| Anchored queries | 2 | 1 | 0 | 0 | 1 | 0 | 0 | 4 |
| Writes and deletes | 22 | 8 | 0 | 3 | 3 | 0 | 0 | 36 |
| Characteristics | 0 | 0 | 0 | 6 | 0 | 0 | 0 | 6 |
| Hearing | 4 | 0 | 0 | 0 | 0 | 0 | 0 | 4 |
| Lab results (blood alcohol, glucose, insulin) | 5 | 2 | 0 | 0 | 0 | 0 | 0 | 7 |
| Clinical records | 0 | 0 | 0 | 0 | 0 | 11 | 0 | 11 |
| ECG and heartbeat series | 1 | 1 | 3 | 0 | 0 | 0 | 0 | 5 |
| Units | 22 | 5 | 0 | 0 | 0 | 0 | 1 | 28 |
| Dates, ranges and paging | 4 | 9 | 0 | 1 | 0 | 0 | 0 | 14 |
| Observers and background delivery | 0 | 0 | 0 | 21 | 2 | 11 | 0 | 34 |
| Expo config plugin | 2 | 1 | 1 | 0 | 1 | 3 | 1 | 9 |
| **All** | **132** | **47** | **13** | **68** | **8** | **25** | **2** | **295** |

Of the 91 exported methods: 53 done, 23 done, differs, 5 built, needs a real iPhone, 8 built, not proved, 1 different on purpose, 1 not possible, 0 skipped. All 95 permission names, 25 native unit strings, 24 observer names and 81 activity names have a row.

## Reading the tables

- Source paths are inside their package. `.m:N` is `RCTAppleHealthKit/RCTAppleHealthKit.m`. `+Name.m:N` is `RCTAppleHealthKit/RCTAppleHealthKit+Name.m`.
- A bare HealthKit name such as `BodyMass` is the identifier of that quantity type.
- Three differences apply almost everywhere: times are ms since 1970, the default unit is HealthKit's own, and errors use the words in API.md.

## Authorization and status

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `isAvailable` (`.m:66`) | `isHealthDataAvailable` | `healthStatus(...).available` | done |  | storecheck: available. unit: withoutAStoreOnlyTheStatusAnswers |
| `initHealthKit` (`.m:71`) | `requestAuthorization` | `requestHealthAuthorization` | done | Success means the request finished, not that access was given. Unknown names are refused here; theirs skips them (`+TypesAndPermissions.m:460-490`). On Exact 3 it runs from a press. | storecheck: no request is needed; asking again answers the same, without a sheet. example: state after asking |
| `getAuthStatus` (`.m:558`) | `authorizationStatusForType:` | `healthStatus` | done, differs | Theirs reports the write status for read types too (`.m:741-757`); `HKDefines.h:76-88` describes saving only. Ours says `prompt` or `unknown` for reads, with the type name on each answer. | storecheck: getAuthStatus: theirs gives the write status for a read; getAuthStatus: ours says unknown for a read |
| `getInfo` (`.m:534`) | none | none | different on purpose | Left out. It returns the library's own name and author. |  |
| option `permissions.read` | object types | `read` | done |  | storecheck: every type asked about is answered, in order |
| option `permissions.write` | sample types | `write` | done |  | storecheck: every write that docs/API.md lists is granted |

## Activity

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getStepCount` (`.m:232`) | StepCount; `HKStatisticsQuery` | `healthStatistics` `steps` with `date` | done, differs | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). | storecheck: getStepCount, with typed-in samples: ours; getStepCount, a day without data: ours is none; getStepCount, a day without data: theirs is 0 |
| `getDistanceWalkingRunning` (`.m:280`) | DistanceWalkingRunning; `HKStatisticsQuery` | `healthStatistics` `distance` with `date` | done, differs | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). | storecheck: getDistanceWalkingRunning, with typed-in samples: ours; getDistanceWalkingRunning, a day without data: ours is none; getDistanceWalkingRunning, a day without data: theirs is 0 |
| `getDistanceCycling` (`.m:292`) | DistanceCycling; `HKStatisticsQuery` | `healthStatistics` `distanceCycling` with `date` | done, differs | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). | storecheck: getDistanceCycling, with typed-in samples: ours; getDistanceCycling, a day without data: ours is none; getDistanceCycling, a day without data: theirs is 0 |
| `getDistanceSwimming` (`.m:304`) | DistanceSwimming; `HKStatisticsQuery` | `healthStatistics` `distanceSwimming` with `date` | done, differs | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). | storecheck: getDistanceSwimming, with typed-in samples: ours; getDistanceSwimming, a day without data: ours is none; getDistanceSwimming, a day without data: theirs is 0 |
| `getFlightsClimbed` (`.m:316`) | FlightsClimbed; `HKStatisticsQuery` | `healthStatistics` `flightsClimbed` with `date` | done, differs | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). | storecheck: getFlightsClimbed, with typed-in samples: ours; getFlightsClimbed, a day without data: ours is none; getFlightsClimbed, a day without data: theirs is 0 |
| `getDailyStepCountSamples` (`.m:262`) | StepCount; `HKStatisticsCollectionQuery` | `healthStatistics` `steps` with `interval` | done, differs | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. | storecheck: getDailyStepCountSamples: ours, every hour, empty ones are none; getDailyStepCountSamples: theirs, only the hours with data |
| `getDailyDistanceWalkingRunningSamples` (`.m:286`) | DistanceWalkingRunning; `HKStatisticsCollectionQuery` | `healthStatistics` `distance` with `interval` | done, differs | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. | storecheck: getDailyDistanceWalkingRunningSamples: ours, every hour, empty ones are none; getDailyDistanceWalkingRunningSamples: theirs, only the hours with data |
| `getDailyDistanceCyclingSamples` (`.m:298`) | DistanceCycling; `HKStatisticsCollectionQuery` | `healthStatistics` `distanceCycling` with `interval` | done, differs | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. | storecheck: getDailyDistanceCyclingSamples: ours, every hour, empty ones are none; getDailyDistanceCyclingSamples: theirs, only the hours with data |
| `getDailyDistanceSwimmingSamples` (`.m:310`) | DistanceSwimming; `HKStatisticsCollectionQuery` | `healthStatistics` `distanceSwimming` with `interval` | done, differs | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. | storecheck: getDailyDistanceSwimmingSamples: ours, every hour, empty ones are none; getDailyDistanceSwimmingSamples: theirs, only the hours with data |
| `getDailyFlightsClimbedSamples` (`.m:322`) | FlightsClimbed; `HKStatisticsCollectionQuery` | `healthStatistics` `flightsClimbed` with `interval` | done, differs | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. | storecheck: getDailyFlightsClimbedSamples: ours, every hour, empty ones are none; getDailyFlightsClimbedSamples: theirs, only the hours with data |
| `getActiveEnergyBurned` (`.m:396`) | ActiveEnergyBurned; `HKStatisticsCollectionQuery` | `healthStatistics` `activeEnergy` with `interval` | done, differs | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. | storecheck: getActiveEnergyBurned: ours, every hour, empty ones are none; getActiveEnergyBurned: theirs, only the hours with data |
| `getBasalEnergyBurned` (`.m:402`) | BasalEnergyBurned; `HKStatisticsCollectionQuery` | `healthStatistics` `basalEnergy` with `interval` | done, differs | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. | storecheck: getBasalEnergyBurned: ours, every hour, empty ones are none; getBasalEnergyBurned: theirs, only the hours with data |
| `getAppleExerciseTime` (`.m:408`) | AppleExerciseTime; `HKStatisticsCollectionQuery` | `healthStatistics` `exerciseTime` with `interval` | built, needs a real iPhone | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. Their default unit is seconds, ours minutes. | No app may write this type, so only empty buckets were read. Passed: storecheck: getAppleExerciseTime: ours, every hour, empty ones are none |
| `getAppleStandTime` (`.m:414`) | AppleStandTime; `HKStatisticsCollectionQuery` | `healthStatistics` `standTime` with `interval` | built, needs a real iPhone | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. Their default unit is seconds, ours minutes. | No app may write this type, so only empty buckets were read. Passed: storecheck: getAppleStandTime: ours, every hour, empty ones are none |
| `getSamples` (`.m:238`) | quantity or workout; `HKSampleQuery` | `healthSamples` or `healthWorkouts` | done, differs | One name for two shapes is split. `tracked` becomes `manual`. An open `start` means all history; theirs defaults it to now. | storecheck: the manual mark; a known run; getLatestWeight: theirs and ours are HealthKit's newest |
| `getActivitySummary` (`.m:594`) | activitySummaryType; `HKActivitySummaryQuery` | `healthActivityRings` | built, needs a real iPhone | Takes `fromDate` and `toDate`. Rows have dates; theirs have none (`+Queries.m:1211-1228`). | No app may write rings; the store had no days. Passed: storecheck: as many days with rings as HealthKit has. unit: ringsIncludeBothDaysUpTo366 |
| permission `Steps` (read, write; `+TypesAndPermissions.m:58, 293`) | StepCount | `steps` (read, write) | done | One word for both names. | storecheck: steps: id, dates, source and unit; steps: saved value |
| permission `StepCount` (read, write; `+TypesAndPermissions.m:60, 295`) | StepCount | `steps` (read, write) | done | One word for both names. | storecheck: steps: id, dates, source and unit; steps: saved value |
| permission `DistanceWalkingRunning` (read, write; `+TypesAndPermissions.m:62, 297`) | DistanceWalkingRunning | `distance` (read, write) | done |  | storecheck: distance: id, dates, source and unit; distance: saved value |
| permission `RunningSpeed` (read, write; `+TypesAndPermissions.m:64, 299`) | RunningSpeed | `runningSpeed` (read, write) | done | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. | storecheck: runningSpeed: id, dates, source and unit; runningSpeed: saved value |
| permission `DistanceCycling` (read, write; `+TypesAndPermissions.m:70, 305`) | DistanceCycling | `distanceCycling` (read, write) | done |  | storecheck: distanceCycling: id, dates, source and unit; distanceCycling: saved value |
| permission `DistanceSwimming` (read, write; `+TypesAndPermissions.m:72, 307`) | DistanceSwimming | `distanceSwimming` (read, write) | done |  | storecheck: distanceSwimming: id, dates, source and unit; distanceSwimming: saved value |
| permission `BasalEnergyBurned` (read, write; `+TypesAndPermissions.m:74, 309`) | BasalEnergyBurned | `basalEnergy` (read, write) | done |  | storecheck: basalEnergy: id, dates, source and unit; basalEnergy: saved value |
| permission `ActiveEnergyBurned` (read, write; `+TypesAndPermissions.m:76, 311`) | ActiveEnergyBurned | `activeEnergy` (read, write) | done |  | storecheck: activeEnergy: id, dates, source and unit; activeEnergy: saved value |
| permission `FlightsClimbed` (read, write; `+TypesAndPermissions.m:78, 313`) | FlightsClimbed | `flightsClimbed` (read, write) | done |  | storecheck: flightsClimbed: id, dates, source and unit; flightsClimbed: saved value |
| permission `NikeFuel` (read; `+TypesAndPermissions.m:80`) | NikeFuel | `nikeFuel` (read) | built, needs a real iPhone | Theirs has the permission but no method. Ours reads samples. | No app may write this type, so no sample was read. Passed: storecheck: nikeFuel: nothing recorded reads as nothing |
| permission `AppleStandTime` (read; `+TypesAndPermissions.m:82`) | AppleStandTime | `standTime` (read) | built, needs a real iPhone |  | No app may write this type, so no sample was read. Passed: storecheck: standTime: nothing recorded reads as nothing |
| permission `AppleExerciseTime` (read; `+TypesAndPermissions.m:84`) | AppleExerciseTime | `exerciseTime` (read) | built, needs a real iPhone |  | No app may write this type, so no sample was read. Passed: storecheck: exerciseTime: nothing recorded reads as nothing |
| permission `RunningPower` (read, write; `+TypesAndPermissions.m:86, 315`) | RunningPower | `runningPower` (read, write) | done | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. | storecheck: runningPower: id, dates, source and unit; runningPower: saved value |
| permission `RunningStrideLength` (read, write; `+TypesAndPermissions.m:92, 321`) | RunningStrideLength | `runningStrideLength` (read, write) | done | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. | storecheck: runningStrideLength: id, dates, source and unit; runningStrideLength: saved value |
| permission `RunningVerticalOscillation` (read, write; `+TypesAndPermissions.m:98, 327`) | RunningVerticalOscillation | `runningVerticalOscillation` (read, write) | done | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. | storecheck: runningVerticalOscillation: id, dates, source and unit; runningVerticalOscillation: saved value |
| permission `RunningGroundContactTime` (read, write; `+TypesAndPermissions.m:104, 333`) | RunningGroundContactTime | `runningGroundContactTime` (read, write) | done | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. | storecheck: runningGroundContactTime: id, dates, source and unit; runningGroundContactTime: saved value |
| permission `ActivitySummary` (read; `+TypesAndPermissions.m:244`) | activitySummaryType | `activityRings` (read) | built, needs a real iPhone |  | Asked; no rings to read. Passed: storecheck: every type asked about is answered, in order; as many days with rings as HealthKit has |

## Body

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getLatestWeight` (`.m:100`) | BodyMass; `HKSampleQuery` | `healthSamples` `weight`, `order: "newest", limit: 1` | done | Their default unit is `lb`, ours `kg`. | storecheck: getLatestWeight: theirs and ours are HealthKit's newest; getLatestWeight: the same value |
| `getWeightSamples` (`.m:106`) | BodyMass; `HKSampleQuery` | `healthSamples` `weight` | done | Their default unit is `lb`, ours `kg`. | storecheck: getWeightSamples: ours, ids and dates; getWeightSamples: ours in lb, the same |
| `getLatestHeight` (`.m:118`) | Height; `HKSampleQuery` | `healthSamples` `height`, `order: "newest", limit: 1` | done | Their default unit is `in`, ours `m`. | storecheck: getLatestHeight: theirs and ours are HealthKit's newest; getLatestHeight: the same value |
| `getHeightSamples` (`.m:124`) | Height; `HKSampleQuery` | `healthSamples` `height` | done | Their default unit is `in`, ours `m`. | storecheck: getHeightSamples: ours, ids and dates; getHeightSamples: ours in in, the same |
| `getLatestWaistCircumference` (`.m:136`) | WaistCircumference; `HKSampleQuery` | `healthSamples` `waistCircumference`, `order: "newest", limit: 1` | done | Their default unit is `in`, ours `m`. | storecheck: getLatestWaistCircumference: theirs and ours are HealthKit's newest; getLatestWaistCircumference: the same value |
| `getWaistCircumferenceSamples` (`.m:142`) | WaistCircumference; `HKSampleQuery` | `healthSamples` `waistCircumference` | done | Their default unit is `in`, ours `m`. | storecheck: getWaistCircumferenceSamples: ours, ids and dates; getWaistCircumferenceSamples: ours in in, the same |
| `getLatestLeanBodyMass` (`.m:214`) | LeanBodyMass; `HKSampleQuery` | `healthSamples` `leanBodyMass`, `order: "newest", limit: 1` | done | Their default unit is `lb`, ours `kg`. | storecheck: getLatestLeanBodyMass: theirs and ours are HealthKit's newest; getLatestLeanBodyMass: the same value |
| `getLeanBodyMassSamples` (`.m:220`) | LeanBodyMass; `HKSampleQuery` | `healthSamples` `leanBodyMass` | done | Their default unit is `lb`, ours `kg`. | storecheck: getLeanBodyMassSamples: ours, ids and dates; getLeanBodyMassSamples: ours in lb, the same |
| `getLatestBmi` (`.m:172`) | BodyMassIndex; `HKSampleQuery` | `healthSamples` `bmi`, `order: "newest", limit: 1` | done |  | storecheck: getLatestBmi: theirs and ours are HealthKit's newest; getLatestBmi: the same value |
| `getBmiSamples` (`.m:178`) | BodyMassIndex; `HKSampleQuery` | `healthSamples` `bmi` | done |  | storecheck: getBmiSamples: ours, ids and dates; getBmiSamples: ours in count, the same |
| `getLatestBodyFatPercentage` (`.m:190`) | BodyFatPercentage; `HKSampleQuery` | `healthSamples` `bodyFat`, `order: "newest", limit: 1` | done | Both answer 0 to 100 (`+Methods_Body.m:422`). | storecheck: getLatestBodyFatPercentage: theirs and ours are HealthKit's newest; getLatestBodyFatPercentage: the same value |
| `getBodyFatPercentageSamples` (`.m:196`) | BodyFatPercentage; `HKSampleQuery` | `healthSamples` `bodyFat` | done, differs | Theirs answers 0 to 1 here (`+Methods_Body.m:440`). Ours is 0 to 100, or `unit: "fraction"`. | storecheck: getBodyFatPercentageSamples: ours, ids and dates; getBodyFatPercentageSamples: ours in percent, 100 times theirs |
| permission `Height` (read, write; `+TypesAndPermissions.m:21, 272`) | Height | `height` (read, write) | done |  | storecheck: height: id, dates, source and unit; height: saved value |
| permission `Weight` (read, write; `+TypesAndPermissions.m:23, 278`) | BodyMass | `weight` (read, write) | done | One word for both names. | storecheck: weight: id, dates, source and unit; weight: saved value |
| permission `BodyMass` (read, write; `+TypesAndPermissions.m:38, 280`) | BodyMass | `weight` (read, write) | done | One word for both names. | storecheck: weight: id, dates, source and unit; weight: saved value |
| permission `WaistCircumference` (read, write; `+TypesAndPermissions.m:33, 276`) | WaistCircumference | `waistCircumference` (read, write) | done |  | storecheck: waistCircumference: id, dates, source and unit; waistCircumference: saved value |
| permission `BodyFatPercentage` (read, write; `+TypesAndPermissions.m:40, 282`) | BodyFatPercentage | `bodyFat` (read, write) | done |  | storecheck: bodyFat: id, dates, source and unit; bodyFat: saved value |
| permission `BodyMassIndex` (read, write; `+TypesAndPermissions.m:42, 284`) | BodyMassIndex | `bmi` (read, write) | done |  | storecheck: bmi: id, dates, source and unit; bmi: saved value |
| permission `LeanBodyMass` (read, write; `+TypesAndPermissions.m:44, 286`) | LeanBodyMass | `leanBodyMass` (read, write) | done |  | storecheck: leanBodyMass: id, dates, source and unit; leanBodyMass: saved value |

## Vitals

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getLatestPeakFlow` (`.m:154`) | PeakExpiratoryFlowRate; `HKSampleQuery` | `healthSamples` `peakFlow`, `order: "newest", limit: 1` | done |  | storecheck: getLatestPeakFlow: theirs and ours are HealthKit's newest; getLatestPeakFlow: the same value |
| `getPeakFlowSamples` (`.m:160`) | PeakExpiratoryFlowRate; `HKSampleQuery` | `healthSamples` `peakFlow` | done |  | storecheck: getPeakFlowSamples: ours, ids and dates; getPeakFlowSamples: ours in L/min, the same |
| `getHeartRateSamples` (`.m:378`) | HeartRate; `HKSampleQuery` | `healthSamples` `heartRate` | done |  | storecheck: getHeartRateSamples: ours, ids and dates; getHeartRateSamples: ours in count/min, the same |
| `getRestingHeartRate` (`.m:384`) | RestingHeartRate; `HKSampleQuery` | `healthSamples` `restingHeartRate` | done | Same data as `getRestingHeartRateSamples`. | storecheck: getRestingHeartRate: ours, ids and dates; getRestingHeartRate: ours in count/min, the same |
| `getRestingHeartRateSamples` (`.m:456`) | RestingHeartRate; `HKSampleQuery` | `healthSamples` `restingHeartRate` | done |  | storecheck: getRestingHeartRateSamples: ours, ids and dates; getRestingHeartRateSamples: ours in count/min, the same |
| `getWalkingHeartRateAverage` (`.m:390`) | WalkingHeartRateAverage; `HKSampleQuery` | `healthSamples` `walkingHeartRateAverage` | built, needs a real iPhone |  | No app may write this type, so no sample was read. Passed: storecheck: getWalkingHeartRateAverage and walkingHeartRateAverage: neither has any |
| `getHeartRateVariabilitySamples` (`.m:444`) | HeartRateVariabilitySDNN; `HKSampleQuery` | `healthSamples` `heartRateVariability` | done | Theirs is fixed to seconds (`+Methods_Vitals.m:153`). Ours defaults to `ms`; pass `unit: "s"`. | storecheck: getHeartRateVariabilitySamples: ours, ids and dates; getHeartRateVariabilitySamples: ours in s, the same |
| `getVo2MaxSamples` (`.m:420`) | VO2Max; `HKSampleQuery` | `healthSamples` `vo2Max` | done |  | storecheck: getVo2MaxSamples: ours, ids and dates; getVo2MaxSamples: ours in ml/(kg*min), the same |
| `getBodyTemperatureSamples` (`.m:426`) | BodyTemperature; `HKSampleQuery` | `healthSamples` `bodyTemperature` | done | Both default to Celsius on read. | storecheck: getBodyTemperatureSamples: ours, ids and dates; getBodyTemperatureSamples: ours in degC, the same |
| `getRespiratoryRateSamples` (`.m:438`) | RespiratoryRate; `HKSampleQuery` | `healthSamples` `respiratoryRate` | done |  | storecheck: getRespiratoryRateSamples: ours, ids and dates; getRespiratoryRateSamples: ours in count/min, the same |
| `getOxygenSaturationSamples` (`.m:462`) | OxygenSaturation; `HKSampleQuery` | `healthSamples` `oxygenSaturation` | done, differs | Theirs answers 0 to 1. Ours is 0 to 100, or `unit: "fraction"`. | storecheck: getOxygenSaturationSamples: ours, ids and dates; getOxygenSaturationSamples: ours in percent, 100 times theirs |
| `getBloodPressureSamples` (`.m:432`) | BloodPressure correlation | `healthSamples` `bloodPressure` | done | Both numbers come in `parts`. Ours also gives id and source. | iOS 27.1. Skipped on 26.5, whose sheet leaves blood pressure out. storecheck: getBloodPressureSamples: ours; getBloodPressureSamples: ours has ids; both parts |
| permission `PeakFlow` (read, write; `+TypesAndPermissions.m:31, 274`) | PeakExpiratoryFlowRate | `peakFlow` (read, write) | done |  | storecheck: peakFlow: id, dates, source and unit; peakFlow: saved value |
| permission `HeartRate` (read, write; `+TypesAndPermissions.m:196, 452`) | HeartRate | `heartRate` (read, write) | done |  | storecheck: heartRate: id, dates, source and unit; heartRate: saved value |
| permission `WalkingHeartRateAverage` (read; `+TypesAndPermissions.m:198`) | WalkingHeartRateAverage | `walkingHeartRateAverage` (read) | built, needs a real iPhone |  | No app may write this type, so no sample was read. Passed: storecheck: walkingHeartRateAverage: nothing recorded reads as nothing |
| permission `RestingHeartRate` (read; `+TypesAndPermissions.m:200`) | RestingHeartRate | `restingHeartRate` (read) | done |  | storecheck: restingHeartRate: id, dates, source and unit |
| permission `HeartRateVariability` (read; `+TypesAndPermissions.m:202`) | HeartRateVariabilitySDNN | `heartRateVariability` (read) | done |  | storecheck: heartRateVariability: id, dates, source and unit |
| permission `Vo2Max` (read; `+TypesAndPermissions.m:206`) | VO2Max | `vo2Max` (read) | done |  | storecheck: vo2Max: id, dates, source and unit |
| permission `BodyTemperature` (read, write; `+TypesAndPermissions.m:208, 288`) | BodyTemperature | `bodyTemperature` (read, write) | done |  | storecheck: bodyTemperature: id, dates, source and unit; bodyTemperature: saved value |
| permission `BloodPressureSystolic` (read; `+TypesAndPermissions.m:210`) | BloodPressureSystolic | `bloodPressure` (read, write) | done | Ask for `bloodPressure`, read as `bloodPressureSystolic`. | iOS 27.1. Skipped on 26.5. storecheck: bloodPressureSystolic: alone, and its average; an app may save blood pressure |
| permission `BloodPressureDiastolic` (read; `+TypesAndPermissions.m:212`) | BloodPressureDiastolic | `bloodPressure` (read, write) | done | Ask for `bloodPressure`, read as `bloodPressureDiastolic`. | iOS 27.1. Skipped on 26.5. storecheck: bloodPressureDiastolic: alone, and its average; an app may save blood pressure |
| permission `RespiratoryRate` (read; `+TypesAndPermissions.m:214`) | RespiratoryRate | `respiratoryRate` (read) | done |  | storecheck: respiratoryRate: id, dates, source and unit |
| permission `OxygenSaturation` (read; `+TypesAndPermissions.m:216`) | OxygenSaturation | `oxygenSaturation` (read) | done |  | storecheck: oxygenSaturation: id, dates, source and unit |

## Nutrition

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getEnergyConsumedSamples` (`.m:328`) | DietaryEnergyConsumed; `HKSampleQuery` | `healthSamples` `dietaryEnergy` | done |  | storecheck: getEnergyConsumedSamples: ours, ids and dates; getEnergyConsumedSamples: ours in kcal, the same |
| `getProteinSamples` (`.m:333`) | DietaryProtein; `HKSampleQuery` | `healthSamples` `protein` | done |  | storecheck: getProteinSamples: ours, ids and dates; getProteinSamples: ours in g, the same |
| `getFiberSamples` (`.m:338`) | DietaryFiber; `HKSampleQuery` | `healthSamples` `fiber` | done |  | storecheck: getFiberSamples: ours, ids and dates; getFiberSamples: ours in g, the same |
| `getTotalFatSamples` (`.m:343`) | DietaryFatTotal; `HKSampleQuery` | `healthSamples` `fatTotal` | done |  | storecheck: getTotalFatSamples: ours, ids and dates; getTotalFatSamples: ours in g, the same |
| `getCarbohydratesSamples` (`.m:480`) | DietaryCarbohydrates; `HKSampleQuery` | `healthSamples` `carbohydrates` | done |  | storecheck: getCarbohydratesSamples: ours, ids and dates; getCarbohydratesSamples: ours in g, the same |
| `getWater` (`.m:360`) | DietaryWater; `HKStatisticsQuery` | `healthStatistics` `water` with `date` | done, differs | Theirs is fixed to litres, ours defaults to `mL`. No data is none. | storecheck: getWater, with typed-in samples: ours; getWater, a day without data: ours is none; water: value in mL |
| `getWaterSamples` (`.m:372`) | DietaryWater; `HKSampleQuery` | `healthSamples` `water` | done | Theirs is fixed to litres; pass `unit: "L"`. | storecheck: getWaterSamples: ours, ids and dates; getWaterSamples: ours in L, the same |
| permission `Biotin` (read, write; `+TypesAndPermissions.m:113, 342`); `saveFood` key `biotin` | DietaryBiotin | `biotin` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: biotin: id, dates, source and unit; biotin: saved value |
| permission `Caffeine` (read, write; `+TypesAndPermissions.m:115, 344`); `saveFood` key `caffeine` | DietaryCaffeine | `caffeine` (read, write) | built, not proved | Also a `parts` entry of `food`. | Saving it as a food part is not checked. Passed: storecheck: caffeine: id, dates, source and unit; caffeine: saved value; its parts |
| permission `Calcium` (read, write; `+TypesAndPermissions.m:117, 346`); `saveFood` key `calcium` | DietaryCalcium | `calcium` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: calcium: id, dates, source and unit; calcium: saved value |
| permission `Carbohydrates` (read, write; `+TypesAndPermissions.m:119, 348`); `saveFood` key `carbohydrates` | DietaryCarbohydrates | `carbohydrates` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: carbohydrates: id, dates, source and unit; carbohydrates: saved value |
| permission `Chloride` (read, write; `+TypesAndPermissions.m:121, 350`); `saveFood` key `chloride` | DietaryChloride | `chloride` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: chloride: id, dates, source and unit; chloride: saved value |
| permission `Cholesterol` (read, write; `+TypesAndPermissions.m:123, 352`); `saveFood` key `cholesterol` | DietaryCholesterol | `cholesterol` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: cholesterol: id, dates, source and unit; cholesterol: saved value |
| permission `Copper` (read, write; `+TypesAndPermissions.m:125, 354`); `saveFood` key `copper` | DietaryCopper | `copper` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: copper: id, dates, source and unit; copper: saved value |
| permission `EnergyConsumed` (read, write; `+TypesAndPermissions.m:127, 356`); `saveFood` key `energy` | DietaryEnergyConsumed | `dietaryEnergy` (read, write) | done | Also a `parts` entry of `food`. | storecheck: dietaryEnergy: id, dates, source and unit; dietaryEnergy: saved value; a saved food; its saved parts; saveFood: in kcal and grams |
| permission `FatMonounsaturated` (read, write; `+TypesAndPermissions.m:129, 358`); `saveFood` key `fatMonounsaturated` | DietaryFatMonounsaturated | `fatMonounsaturated` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: fatMonounsaturated: id, dates, source and unit; fatMonounsaturated: saved value |
| permission `FatPolyunsaturated` (read, write; `+TypesAndPermissions.m:131, 360`); `saveFood` key `fatPolyunsaturated` | DietaryFatPolyunsaturated | `fatPolyunsaturated` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: fatPolyunsaturated: id, dates, source and unit; fatPolyunsaturated: saved value |
| permission `FatSaturated` (read, write; `+TypesAndPermissions.m:133, 362`); `saveFood` key `fatSaturated` | DietaryFatSaturated | `fatSaturated` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: fatSaturated: id, dates, source and unit; fatSaturated: saved value |
| permission `FatTotal` (read, write; `+TypesAndPermissions.m:135, 364`); `saveFood` key `fatTotal` | DietaryFatTotal | `fatTotal` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: fatTotal: id, dates, source and unit; fatTotal: saved value |
| permission `Fiber` (read, write; `+TypesAndPermissions.m:137, 366`); `saveFood` key `fiber` | DietaryFiber | `fiber` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: fiber: id, dates, source and unit; fiber: saved value |
| permission `Folate` (read, write; `+TypesAndPermissions.m:139, 368`); `saveFood` key `folate` | DietaryFolate | `folate` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: folate: id, dates, source and unit; folate: saved value |
| permission `Iodine` (read, write; `+TypesAndPermissions.m:141, 370`); `saveFood` key `iodine` | DietaryIodine | `iodine` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: iodine: id, dates, source and unit; iodine: saved value |
| permission `Iron` (read, write; `+TypesAndPermissions.m:143, 372`); `saveFood` key `iron` | DietaryIron | `iron` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: iron: id, dates, source and unit; iron: saved value |
| permission `Magnesium` (read, write; `+TypesAndPermissions.m:145, 374`); `saveFood` key `magnesium` | DietaryMagnesium | `magnesium` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: magnesium: id, dates, source and unit; magnesium: saved value |
| permission `Manganese` (read, write; `+TypesAndPermissions.m:147, 376`); `saveFood` key `manganese` | DietaryManganese | `manganese` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: manganese: id, dates, source and unit; manganese: saved value |
| permission `Molybdenum` (read, write; `+TypesAndPermissions.m:149, 378`); `saveFood` key `molybdenum` | DietaryMolybdenum | `molybdenum` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: molybdenum: id, dates, source and unit; molybdenum: saved value |
| permission `Niacin` (read, write; `+TypesAndPermissions.m:151, 380`); `saveFood` key `niacin` | DietaryNiacin | `niacin` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: niacin: id, dates, source and unit; niacin: saved value |
| permission `PantothenicAcid` (read, write; `+TypesAndPermissions.m:153, 382`); `saveFood` key `pantothenicAcid` | DietaryPantothenicAcid | `pantothenicAcid` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: pantothenicAcid: id, dates, source and unit; pantothenicAcid: saved value |
| permission `Phosphorus` (read, write; `+TypesAndPermissions.m:155, 384`); `saveFood` key `phosphorus` | DietaryPhosphorus | `phosphorus` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: phosphorus: id, dates, source and unit; phosphorus: saved value |
| permission `Potassium` (read, write; `+TypesAndPermissions.m:157, 386`); `saveFood` key `potassium` | DietaryPotassium | `potassium` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: potassium: id, dates, source and unit; potassium: saved value |
| permission `Protein` (read, write; `+TypesAndPermissions.m:159, 388`); `saveFood` key `protein` | DietaryProtein | `protein` (read, write) | done | Also a `parts` entry of `food`. | storecheck: protein: id, dates, source and unit; protein: saved value; a saved food; its saved parts |
| permission `Riboflavin` (read, write; `+TypesAndPermissions.m:161, 390`); `saveFood` key `riboflavin` | DietaryRiboflavin | `riboflavin` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: riboflavin: id, dates, source and unit; riboflavin: saved value |
| permission `Selenium` (read, write; `+TypesAndPermissions.m:163, 392`); `saveFood` key `selenium` | DietarySelenium | `selenium` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: selenium: id, dates, source and unit; selenium: saved value |
| permission `Sodium` (read, write; `+TypesAndPermissions.m:165, 394`); `saveFood` key `sodium` | DietarySodium | `sodium` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: sodium: id, dates, source and unit; sodium: saved value |
| permission `Sugar` (read, write; `+TypesAndPermissions.m:167, 396`); `saveFood` key `sugar` | DietarySugar | `sugar` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: sugar: id, dates, source and unit; sugar: saved value |
| permission `Thiamin` (read, write; `+TypesAndPermissions.m:169, 398`); `saveFood` key `thiamin` | DietaryThiamin | `thiamin` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: thiamin: id, dates, source and unit; thiamin: saved value |
| permission `VitaminA` (read, write; `+TypesAndPermissions.m:171, 400`); `saveFood` key `vitaminA` | DietaryVitaminA | `vitaminA` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: vitaminA: id, dates, source and unit; vitaminA: saved value |
| permission `VitaminB12` (read, write; `+TypesAndPermissions.m:173, 402`); `saveFood` key `vitaminB12` | DietaryVitaminB12 | `vitaminB12` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: vitaminB12: id, dates, source and unit; vitaminB12: saved value |
| permission `VitaminB6` (read, write; `+TypesAndPermissions.m:175, 404`); `saveFood` key `vitaminB6` | DietaryVitaminB6 | `vitaminB6` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: vitaminB6: id, dates, source and unit; vitaminB6: saved value |
| permission `VitaminC` (read, write; `+TypesAndPermissions.m:177, 406`); `saveFood` key `vitaminC` | DietaryVitaminC | `vitaminC` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: vitaminC: id, dates, source and unit; vitaminC: saved value |
| permission `VitaminD` (read, write; `+TypesAndPermissions.m:179, 408`); `saveFood` key `vitaminD` | DietaryVitaminD | `vitaminD` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: vitaminD: id, dates, source and unit; vitaminD: saved value |
| permission `VitaminE` (read, write; `+TypesAndPermissions.m:181, 410`); `saveFood` key `vitaminE` | DietaryVitaminE | `vitaminE` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: vitaminE: id, dates, source and unit; vitaminE: saved value |
| permission `VitaminK` (read, write; `+TypesAndPermissions.m:183, 412`); `saveFood` key `vitaminK` | DietaryVitaminK | `vitaminK` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: vitaminK: id, dates, source and unit; vitaminK: saved value |
| permission `Zinc` (read, write; `+TypesAndPermissions.m:185, 414`); `saveFood` key `zinc` | DietaryZinc | `zinc` (read, write) | built, not proved | Also a `parts` entry of `food`. | Not checked as a food part. Passed: storecheck: zinc: id, dates, source and unit; zinc: saved value |
| permission `Water` (read, write; `+TypesAndPermissions.m:187, 416`) | DietaryWater | `water` (read, write) | done |  | storecheck: water: id, dates, source and unit; water: saved value |
| `getWaterSamples` option `includeManuallyAdded` | predicate | `includeManual` | done | Theirs reads it and ignores it. Ours applies it. | storecheck: without typed-in samples, those without the mark stay; getWater, without typed-in samples: ours |

## Sleep

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getSleepSamples` (`.m:528`) | SleepAnalysis; `HKSampleQuery` | `healthSamples` `sleep`, or `healthSleep` | done | Raw stages in `healthSamples`. `healthSleep` adds whole sessions. Category words are lower camel case. | storecheck: getSleepSamples: ours; a night that began before the range: ours has all of it; the night: stages in order |
| permission `SleepAnalysis` (read, write; `+TypesAndPermissions.m:223, 425`) | SleepAnalysis (category) | `sleep` (read, write) | done |  | storecheck: getSleepSamples: ours; saved stages, by HealthKit's numbers |

## Mindfulness

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getMindfulSession` (`.m:540`) | MindfulSession; `HKSampleQuery` | `healthSamples` or `healthStatistics` `mindfulMinutes` | done | Ours also gives id and source. Totals join overlapping sessions. | storecheck: getMindfulSession: ours; getMindfulSession: ours has the minutes; overlapping sessions count once, cut at the edge |
| permission `MindfulSession` (read, write; `+TypesAndPermissions.m:230, 430`) | MindfulSession (category) | `mindfulMinutes` (read, write) | done |  | storecheck: getMindfulSession: ours; a saved session |

## Workouts and routes

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getWorkoutRouteSamples` (`.m:250`) | workoutRoute; `HKWorkoutRouteQuery` | `healthRoute` | done, differs | Paged points. Adds horizontal and vertical accuracy and course. Speed accuracy and route level fields are missing, see Gaps. | storecheck: getWorkoutRouteSamples: ours; a route in two parts, values the sensor marked as not valid are none; the same route in pages of two |
| permission `Workout` (read, write; `+TypesAndPermissions.m:232, 435`) | workoutType | `workouts` (read, write) | done |  | storecheck: a known run; a saved run |
| permission `WorkoutRoute` (read, write; `+TypesAndPermissions.m:234, 440`) | workoutRouteType | `workoutRoutes` (read) | done, differs | Write is not offered. Neither library has a method that writes it. | storecheck: a route in two parts, values the sensor marked as not valid are none |
| activity names: 78 in `Constants.Activities` plus `DanceInspiredTraining`, `MixedMetabolicCardioTraining`, `Other` (`+TypesAndPermissions.m:508-593`) | `HKWorkoutActivityType` | same names in lower camel case | built, not proved | All 81 are in our `activity` list, which also has `swimBikeRun`, `transition`, `underwaterDiving`. | 11 names are compared with HealthKit's numbers, not all 81. Passed: storecheck: a known run; cycling saves its own kind of distance; swimming saves its own kind of distance. unit: activitiesHaveHealthKitsNumbers |
| result `activityId`, `activityName` | `HKWorkoutActivityType` | `activity`, `apple.activityType` | done, differs | `activity` is the name. The number is documented for `other` only. | storecheck: getAnchoredWorkouts: ours, with `manual`, and the one without metadata. unit: unknownValuesStillMapAndTheAnchorMovesOn |
| enum `EventType` (8 workout event names) | `HKWorkoutEventType` | `events[].type` | built, not proved | Lower camel case. `pause or resume request` is `pauseOrResumeRequest`. | lap, segment and marker are read by name; the other five are not. Passed: storecheck: its events |

## Anchored queries

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getAnchoredWorkouts` (`.m:244`) | workout; `HKAnchoredObjectQuery` | `healthChanges` `workouts` | done | Also reports deletions, which theirs drops (`+Queries.m:500-577`). | storecheck: a new workout; a deleted workout; getAnchoredWorkouts after a deletion: ours does |
| option `anchor` | `HKQueryAnchor` | `after`, `next` | done, differs | Our cursor is our own format. A stored anchor from theirs is not accepted. | storecheck: the same cursor gives the same again; one at a time, nothing is lost; damaged text |
| `getAnchoredWorkouts` option `endDate` | predicate | none | different on purpose | `healthChanges` takes `start` only, so new data is never cut off. |  |
| `getAnchoredWorkouts` option `startDate` | predicate | `start` | done | First call only; it is kept inside `next`. | storecheck: the first call: everything from start; what was added, and not what lies before start |

## Writes and deletes

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `saveWeight` (`.m:112`) | BodyMass | `saveHealthSamples` `weight` | done | Ours needs `unit`; their default is `pound`. | storecheck: weight: saved id and dates; weight: saved value; weight we saved, read by getWeightSamples |
| `saveHeight` (`.m:130`) | Height | `saveHealthSamples` `height` | done | Ours needs `unit`; their default is `inch`. | storecheck: height: saved id and dates; height: saved value; height we saved, read by getHeightSamples |
| `saveWaistCircumference` (`.m:148`) | WaistCircumference | `saveHealthSamples` `waistCircumference` | done | Ours needs `unit`; their default is `inch`. | storecheck: waistCircumference: saved id and dates; waistCircumference: saved value; waistCircumference we saved, read by getWaistCircumferenceSamples |
| `savePeakFlow` (`.m:166`) | PeakExpiratoryFlowRate | `saveHealthSamples` `peakFlow` | done | Ours needs `unit`; their default is L/min. | storecheck: peakFlow: saved id and dates; peakFlow: saved value; peakFlow we saved, read by getPeakFlowSamples |
| `saveBmi` (`.m:184`) | BodyMassIndex | `saveHealthSamples` `bmi` | done | Unit is `count`. | storecheck: bmi: saved id and dates; bmi: saved value; bmi we saved, read by getBmiSamples |
| `saveBodyFatPercentage` (`.m:202`) | BodyFatPercentage | `saveHealthSamples` `bodyFat` | done | 0 to 100 in both, with `unit: "percent"`. Ours returns ids. | storecheck: bodyFat: saved id and dates; bodyFat: saved value; bodyFat we saved, read by getBodyFatPercentageSamples |
| `saveBodyTemperature` (`.m:208`) | BodyTemperature | `saveHealthSamples` `bodyTemperature` | done | Ours needs `unit`; their default is `fahrenheit`. | storecheck: bodyTemperature: saved id and dates; bodyTemperature: saved value; bodyTemperature we saved, read by getBodyTemperatureSamples |
| `saveLeanBodyMass` (`.m:226`) | LeanBodyMass | `saveHealthSamples` `leanBodyMass` | done | Ours needs `unit`; their default is `pound`. | storecheck: leanBodyMass: saved id and dates; leanBodyMass: saved value; leanBodyMass we saved, read by getLeanBodyMassSamples |
| `saveSteps` (`.m:268`) | StepCount | `saveHealthSamples` `steps` | done | Unit is `count`. | storecheck: steps: saved id and dates; steps: saved value; steps we saved, read by getDailyStepCountSamples |
| `saveWalkingRunningDistance` (`.m:274`) | DistanceWalkingRunning | `saveHealthSamples` `distance` | done | Ours needs `unit`; their default is `meter`. | storecheck: distance: saved id and dates; distance: saved value; distance we saved, read by getDailyDistanceWalkingRunningSamples |
| `saveHeartRateSample` (`.m:366`) | HeartRate | `saveHealthSamples` `heartRate` | done | Ours needs `unit`; their default is `bpm`. | storecheck: heartRate: saved id and dates; heartRate: saved value; heartRate we saved, read by getHeartRateSamples |
| `saveBloodAlcoholContent` (`.m:576`) | BloodAlcoholContent | `saveHealthSamples` `bloodAlcohol` | done, differs | Theirs takes a fraction under `percent` (`+Methods_LabTests.m:79`). Ours takes `percent` 0 to 100, or `fraction`. | storecheck: bloodAlcohol: saved id and dates; bloodAlcohol: saved value; bloodAlcohol we saved, read by getBloodAlcoholContentSamples |
| `saveWater` (`.m:354`) | DietaryWater | `saveHealthSamples` `water` | done | Ours needs `unit`; their default is litres. | storecheck: water: saved id and dates; water: saved value; water we saved, read by getWaterSamples |
| `saveMindfulSession` (`.m:546`) | MindfulSession | `saveHealthSamples` `mindfulMinutes` | done | Needs `start` and `end`, takes no value. | storecheck: a saved session; mindful minutes we saved, read by getMindfulSession; a session without an end |
| `saveFood` (`.m:348`) | Food correlation | `saveHealthSamples` `food` | done | Needs `name` and at least one part. The meal goes in `metadata` under your key. Returns ids. | storecheck: a saved food; its saved parts; food without a name |
| `saveBloodGlucoseSample` (`.m:516`) | BloodGlucose | `saveHealthSamples` `bloodGlucose` | done | Ours needs `unit`; their default is mmol/L. Meal time is `category`. | storecheck: bloodGlucose: saved id and dates; bloodGlucose: saved value; bloodGlucose: saved metadata |
| `saveCarbohydratesSample` (`.m:504`) | DietaryCarbohydrates | `saveHealthSamples` `carbohydrates` | done | Ours needs `unit`; their default is `gram`. | storecheck: carbohydrates: saved id and dates; carbohydrates: saved value; carbohydrates we saved, read by getCarbohydratesSamples |
| `saveInsulinDeliverySample` (`.m:492`) | InsulinDelivery | `saveHealthSamples` `insulin` | done | Unit `IU`. Delivery reason is `category` `basal` or `bolus`. | storecheck: insulin: saved id and dates; insulin: saved value; insulin: saved metadata |
| `deleteBloodGlucoseSample` (`.m:522`) | BloodGlucose; delete objects | `deleteHealthSamples` `bloodGlucose` | built, not proved | Takes a list of ids and deletes only what your app saved. Returns a count. | Our delete ran on the real store for height, not for this type. Passed: storecheck: deleting three and an unknown id counts three. unit: deleteCountsWhatTheStoreDeleted |
| `deleteCarbohydratesSample` (`.m:510`) | DietaryCarbohydrates; delete objects | `deleteHealthSamples` `carbohydrates` | built, not proved | Takes a list of ids and deletes only what your app saved. Returns a count. | Our delete ran on the real store for height, not for this type. Passed: storecheck: deleting three and an unknown id counts three. unit: deleteCountsWhatTheStoreDeleted |
| `deleteInsulinDeliverySample` (`.m:498`) | InsulinDelivery; delete objects | `deleteHealthSamples` `insulin` | built, not proved | Takes a list of ids and deletes only what your app saved. Returns a count. | Our delete ran on the real store for height, not for this type. Passed: storecheck: deleting three and an unknown id counts three. unit: deleteCountsWhatTheStoreDeleted |
| `saveWorkout` (`.m:552`) | workout | `saveHealthWorkout` | done, differs | `activity` is required; theirs falls back to American football (`+Methods_Workout.m:127`). Returns an id that may be none. | The empty id of a locked phone is unit only. storecheck: a saved run; an unknown activity. unit: aWorkoutSavedWhileLockedHasNoId |
| `saveWorkout` option `type` | workout | `activity` | done, differs | Required, no default. | storecheck: a saved run; an unknown activity |
| `saveWorkout` option `startDate` | workout | `start` | done | Required in both. | storecheck: a saved run |
| `saveWorkout` option `endDate` | workout | `end` | done | Required in both. | storecheck: a saved run |
| `saveWorkout` option `energyBurned` | workout | `energy` | done | Always kcal. | storecheck: duration, energy and distance, whose samples start with the workout; the new energy |
| `saveWorkout` option `energyBurnedUnit` | workout | none | different on purpose | Fixed to kcal. Convert before saving. |  |
| `saveWorkout` option `distance` | workout | `distance` | done, differs | Metres. Refused for activities with no matching distance type. | storecheck: duration, energy and distance, whose samples start with the workout; a distance for yoga |
| `saveWorkout` option `distanceUnit` | workout | none | different on purpose | Fixed to metres. |  |
| `saveWorkout` option `duration` | workout | none | different on purpose | Left out. Theirs reads it and does not use it (`+Methods_Workout.m:130`). |  |
| save option `value` | quantity sample | `value` with `unit` | done, differs | Theirs saves 0 when `value` is missing (`+Utils.m:130-133`). Ours is `invalid`. | unit: aValueNeedsAUnit |
| save option `unit` | `HKUnit` | `unit` | done, differs | Required with a value. No default when writing. | storecheck: saving a value without a unit |
| save option `metadata` (glucose, carbs, insulin) | sample metadata | `metadata[]` | done, differs | Text values only. Keys that start with `HK` are refused; meal time and delivery reason are `category`. | storecheck: bloodGlucose: saved metadata; carbohydrates: saved metadata; insulin: saved metadata. unit: readOnlyTypesAndOurKeysAreRefused |
| `saveFood` option `foodName` | `HKMetadataKeyFoodType` | `name` | done |  | storecheck: a saved food; saveFood: ours reads the name |
| `saveFood` option `mealType` | metadata `HKFoodMeal` | `metadata[]` under your key | done, differs | `HKFoodMeal` is a key theirs made up; keys with `HK` are refused. | example3: food. unit: readOnlyTypesAndOurKeysAreRefused |
| delete argument `id` | object UUID | `type` and `ids[]` | done | Up to 200 a call. | storecheck: deleting three and an unknown id counts three; deleting them again counts none |

## Characteristics

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getBiologicalSex` (`.m:82`) | biologicalSex characteristic | `healthProfile().sex` | built, not proved | Not set or unreadable is none. Theirs says `unknown`, also on errors (`+Methods_Characteristic.m`). | Only a fact that is not set was read. Passed: storecheck: getBiologicalSex: theirs says `unknown` where ours is none |
| `getBloodType` (`.m:88`) | bloodType characteristic | `healthProfile().bloodType` | built, not proved | Same rule as sex. | Only a fact that is not set was read. Passed: storecheck: getBloodType: theirs says `unknown` where ours is none |
| `getDateOfBirth` (`.m:94`) | dateOfBirth characteristic | `healthProfile().birthDate` | built, not proved | `YYYY-MM-DD`. No `age`, since it depends on the day you ask. | Only a fact that is not set was read. Passed: storecheck: getDateOfBirth: both set, or both not |
| permission `DateOfBirth` (read; `+TypesAndPermissions.m:25`) | dateOfBirth characteristic | `birthDate` (read) | built, not proved |  | Only a fact that is not set was read. Passed: storecheck: birth date, sex and blood type, none when not set |
| permission `BiologicalSex` (read; `+TypesAndPermissions.m:27`) | biologicalSex characteristic | `sex` (read) | built, not proved |  | Only a fact that is not set was read. Passed: storecheck: birth date, sex and blood type, none when not set |
| permission `BloodType` (read; `+TypesAndPermissions.m:29`) | bloodType characteristic | `bloodType` (read) | built, not proved |  | Only a fact that is not set was read. Passed: storecheck: birth date, sex and blood type, none when not set |

## Hearing

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getEnvironmentalAudioExposure` (`.m:582`) | EnvironmentalAudioExposure; `HKSampleQuery` | `healthSamples` `environmentalAudio` | done | `dBASPL`. | storecheck: getEnvironmentalAudioExposure: ours, ids and dates; getEnvironmentalAudioExposure: ours in dBASPL, the same |
| `getHeadphoneAudioExposure` (`.m:588`) | HeadphoneAudioExposure; `HKSampleQuery` | `healthSamples` `headphoneAudio` | done | `dBASPL`. | storecheck: getHeadphoneAudioExposure: ours, ids and dates; getHeadphoneAudioExposure: ours in dBASPL, the same |
| permission `EnvironmentalAudioExposure` (read; `+TypesAndPermissions.m:50`) | EnvironmentalAudioExposure | `environmentalAudio` (read) | done |  | storecheck: environmentalAudio: id, dates, source and unit |
| permission `HeadphoneAudioExposure` (read; `+TypesAndPermissions.m:52`) | HeadphoneAudioExposure | `headphoneAudio` (read) | done |  | storecheck: headphoneAudio: id, dates, source and unit |

## Lab results (blood alcohol, glucose, insulin)

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getLatestBloodAlcoholContent` (`.m:564`) | BloodAlcoholContent; `HKSampleQuery` | `healthSamples` `bloodAlcohol`, `order: "newest", limit: 1` | done, differs | Theirs answers 0 to 1. Ours is 0 to 100, or `unit: "fraction"`. | storecheck: getLatestBloodAlcoholContent: theirs and ours are HealthKit's newest; getLatestBloodAlcoholContent: the same value |
| `getBloodAlcoholContentSamples` (`.m:570`) | BloodAlcoholContent; `HKSampleQuery` | `healthSamples` `bloodAlcohol` | done, differs | Same scaling difference. | storecheck: getBloodAlcoholContentSamples: ours, ids and dates; getBloodAlcoholContentSamples: ours in percent, 100 times theirs |
| `getBloodGlucoseSamples` (`.m:474`) | BloodGlucose; `HKSampleQuery` | `healthSamples` `bloodGlucose` | done | Their default unit is mmol/L, ours `mg/dL`. | storecheck: getBloodGlucoseSamples: ours, ids and dates; getBloodGlucoseSamples: ours in mmol/L, the same |
| `getInsulinDeliverySamples` (`.m:486`) | InsulinDelivery; `HKSampleQuery` | `healthSamples` `insulin` | done | `IU`. Adds `basal` or `bolus`. | No check reads `basal` or `bolus` back through us. storecheck: getInsulinDeliverySamples: ours, ids and dates; getInsulinDeliverySamples: ours in IU, the same |
| permission `BloodAlcoholContent` (read, write; `+TypesAndPermissions.m:239, 449`) | BloodAlcoholContent | `bloodAlcohol` (read, write) | done |  | storecheck: bloodAlcohol: id, dates, source and unit; bloodAlcohol: saved value |
| permission `BloodGlucose` (read, write; `+TypesAndPermissions.m:189, 418`) | BloodGlucose | `bloodGlucose` (read, write) | done |  | storecheck: bloodGlucose: id, dates, source and unit; bloodGlucose: saved value |
| permission `InsulinDelivery` (read, write; `+TypesAndPermissions.m:191, 420`) | InsulinDelivery | `insulin` (read, write) | done |  | storecheck: insulin: id, dates, source and unit; insulin: saved value |

## Clinical records

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getClinicalRecords` (`.m:600`) | `HKClinicalType`, `HKClinicalRecord` | none | not possible | Needs an entitlement and a usage text that neither Exact line lets a package or module add. See Sources. |  |
| option `type` (8 record names) | `HKClinicalTypeIdentifier` | none | not possible | Same reason. |  |
| enum `ClinicalRecordType` (`index.d.ts`) | `HKClinicalTypeIdentifier` | none | not possible | Same reason. |  |
| permission `AllergyRecord` (read; `+TypesAndPermissions.m:249`) | clinical AllergyRecord | none | not possible | Needs an entitlement and a usage text that neither Exact line lets a package or module add. See Sources. |  |
| permission `ConditionRecord` (read; `+TypesAndPermissions.m:251`) | clinical ConditionRecord | none | not possible | Same as `getClinicalRecords`. |  |
| permission `CoverageRecord` (read; `+TypesAndPermissions.m:253`) | clinical CoverageRecord | none | not possible | Same as `getClinicalRecords`. |  |
| permission `ImmunizationRecord` (read; `+TypesAndPermissions.m:255`) | clinical ImmunizationRecord | none | not possible | Same as `getClinicalRecords`. |  |
| permission `LabResultRecord` (read; `+TypesAndPermissions.m:257`) | clinical LabResultRecord | none | not possible | Same as `getClinicalRecords`. |  |
| permission `MedicationRecord` (read; `+TypesAndPermissions.m:259`) | clinical MedicationRecord | none | not possible | Same as `getClinicalRecords`. |  |
| permission `ProcedureRecord` (read; `+TypesAndPermissions.m:261`) | clinical ProcedureRecord | none | not possible | Same as `getClinicalRecords`. |  |
| permission `VitalSignRecord` (read; `+TypesAndPermissions.m:263`) | clinical VitalSignRecord | none | not possible | Same as `getClinicalRecords`. |  |

## ECG and heartbeat series

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getElectrocardiogramSamples` (`.m:468`) | electrocardiogramType; `HKElectrocardiogramQuery` | `healthSamples` `electrocardiogram`, then `healthSeries` | built, needs a real iPhone | List first, voltages by page. Theirs returns every voltage at once. | No app may write an ECG. Passed: storecheck: as many ECGs as HealthKit has; the series of an unknown electrocardiogram. unit: seriesPagesBySkipping |
| `getHeartbeatSeriesSamples` (`.m:450`) | HeartbeatSeries; `HKHeartbeatSeriesQuery` | `healthSamples` `heartbeat`, then `healthSeries` | done, differs | List first, beats by page. `precededByGap` becomes `gap`. | storecheck: known heartbeats; their seconds, in pages of two; the missed beats |
| enum `ElectrocardiogramClassification` | `HKElectrocardiogramClassification` | `category` | built, needs a real iPhone | Lower camel case words. There is no `NotSet` word. | No app may write an ECG. Passed: unit: wordListsInExactJsonMatchTheCatalogue |
| permission `Electrocardiogram` (read; `+TypesAndPermissions.m:218`) | electrocardiogramType | `electrocardiogram` (read) | built, needs a real iPhone |  | Asked; no ECG to read. Passed: storecheck: as many ECGs as HealthKit has |
| permission `HeartbeatSeries` (read; `+TypesAndPermissions.m:204`) | HeartbeatSeries | `heartbeat` (read) | done |  | storecheck: known heartbeats |

## Units

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `gram` | gram | `g` | done | Spelled differently. | storecheck: caffeine: value in g |
| `kg` | gram, kilo | `kg` | done |  | storecheck: weight: value in kg |
| `stone` | stone | `st` | done | Spelled differently. | storecheck: weight in st |
| `pound` | pound | `lb` | done | Spelled differently. | storecheck: weight: value in lb |
| `meter` | meter | `m` | done | Spelled differently. | storecheck: distance: value in m |
| `cm` | meter, centi | `cm` | done |  | storecheck: distance in cm |
| `inch` | inch | `in` | done | Spelled differently. | storecheck: distance in in |
| `mile` | mile | `mi` | done | Spelled differently. | storecheck: distance: value in mi |
| `foot` | foot | `ft` | done | Spelled differently. | storecheck: distance in ft |
| `second` | second | `s` | done | Spelled differently. | storecheck: runningGroundContactTime: value in s |
| `minute` | minute | `min` | done | Spelled differently. | storecheck: runningGroundContactTime in min |
| `hour` | hour | `hr` | done | Spelled differently. | storecheck: runningGroundContactTime in hr |
| `day` | day unit | none | done, differs | Divide hours by 24. | `day` is one of the refused words. storecheck: runningGroundContactTime: 52 units that do not fit are invalid |
| `joule` | joule | `J` | done | Spelled differently. | storecheck: basalEnergy: value in J; activeEnergy in J |
| `calorie` | `calorieUnit`, deprecated in iOS 11 (`HKUnit.h`) | none; use `kcal` | skipped | A small calorie is a thousandth of a kcal. |  |
| `count` | count | `count` | done |  | storecheck: steps: value in count |
| `percent` (0 to 1) | percentUnit | `fraction` (0 to 1), `percent` (0 to 100) | done, differs | Theirs means 0 to 1 by `percent`. Ours means 0 to 100. | storecheck: bodyFat: value in percent; bodyFat: value in fraction |
| `bpm` | count per minute | `count/min` | done | Spelled differently. | storecheck: heartRate: value in count/min |
| `fahrenheit` | degF | `degF` | done | Spelled differently. | storecheck: bodyTemperature: value in degF |
| `celsius` | degC | `degC` | done | Spelled differently. | storecheck: bodyTemperature: value in degC |
| `mmhg` | mmHg | `mmHg` | done | Spelled differently. | iOS 27.1. Skipped on 26.5. storecheck: bloodPressureSystolic: alone, and its average |
| `mmolPerL` | glucose mmol per litre | `mmol/L` | done | Spelled differently. | storecheck: bloodGlucose: value in mmol/L |
| `literPerMinute` | litre per minute | `L/min` | done | Spelled differently. | storecheck: peakFlow: value in L/min |
| `mgPerdL` | mg per dL | `mg/dL` | done | Spelled differently. | storecheck: bloodGlucose: value in mg/dL |
| `mlPerKgMin` | ml per kg per minute | `ml/(kg*min)` | done | Spelled differently. | storecheck: vo2Max: value in ml/(kg*min) |
| `kilocalorie` (`Constants.Units`, not handled natively) | kilocalorieUnit | `kcal` | done, differs | Theirs falls back to the method default, and `saveWorkout` drops the energy (`+Utils.m:272-363, 452-461`). | storecheck: activeEnergy: value in kcal |
| unknown unit string | `HKUnit` | failure `invalid` | done, differs | Theirs silently uses the method default (`+Utils.m:272-363`). | storecheck: steps: 55 units that do not fit are invalid |
| `Constants.Units`, `Constants.Permissions`, `Constants.Activities`, `Constants.Observers` | none | typed words in the schema | done, differs | No constants object. Each list is covered row by row here. | unit: typeListsInExactJsonMatchTheCatalogue; wordListsInExactJsonMatchTheCatalogue |

## Dates, ranges and paging

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| option `startDate` | sample predicate | `start` | done | ms since 1970. Some calls can leave it out. | storecheck: a range that starts inside the sample counts its part; a sample that began before the range: ours has it |
| option `endDate` | sample predicate | `end` | built, not proved | ms since 1970, not included. | A sample that starts at `end`: checked on the real store for totals, not for lists. Passed: storecheck: a weight on the edge is in the later bucket only. unit: rangeEdgesKeepWholeSamplesAndDropTouchingOnes |
| option `date` (day to sum) | day predicate | `date`, `zone` | done | `YYYY-MM-DD`, in any IANA zone. Theirs takes an instant and uses the device zone (`+Utils.m:109-114`). | storecheck: getStepCount, with typed-in samples: ours; Europe/Paris 2025-10-26: 25 hours, one bucket; a date that does not exist |
| option `date` (instant to save) | sample start | `start` | done, differs | No default. Theirs uses now. | storecheck: weight: saved id and dates |
| date input format `yyyy-MM-ddTHH:mm:ss.SSSZ` | `Date` | number, ms | done, differs | No date strings to parse (`+Utils.m:67-79`). | storecheck: weight: id, dates, source and unit |
| date output strings in device zone | `Date` | number, ms, plus `zone` | done, differs | `zone` is where the sample was recorded, if the source said. | storecheck: a known run; a night and a nap: dates, start and end |
| range match on sample start only | strict start predicate | overlap | done, differs | Theirs drops samples that began before the range (`+Utils.m:117-119`). Ours keeps them for samples. | storecheck: a sample that began before the range: theirs drops it; a sample that began before the range: ours has it |
| option `ascending` | sort descriptor | `order` | done, differs | `oldest` by default, sorted by start. Theirs defaults to newest first, by end date. | storecheck: pages of one, oldest first; pages of one, newest first; 10,000 heart rates, newest first: each once, in order |
| option `limit` | query limit | `limit`, `after` | done, differs | Always capped, with a default and a next page. Theirs has no default limit. | storecheck: 10,000 heart rates, oldest first: each once, in order; the last row seen was deleted, the next page still works. unit: limitsAreClampedAndDefaulted |
| option `period` (minutes, default 60) | `NSDateComponents` | `interval` | done, differs | `PT15M`, `PT30M`, `PT1H`, `P1D`, `P1W`, `P1M` only, or none for one total. | storecheck: 23 hour day: 23 buckets of one hour; the same sample, 15 and 5 minutes; months from 31 January 2024: edges. unit: intervalMustBeOneOfTheListed |
| option `includeManuallyAdded` | predicate on `HKMetadataKeyWasUserEntered` | `includeManual` | done | Counts everything by default in both. | storecheck: everything counts by default; without typed-in samples, those without the mark stay in the total; without typed-in samples, those without the mark stay |
| option `unit` on reads | `HKUnit` | `unit` | done, differs | Default is HealthKit's unit for the type. A unit that does not fit is `invalid`. | storecheck: weight: value in lb; steps: 55 units that do not fit are invalid |
| option `id` (route) | workout UUID | `id` | done |  | storecheck: a route in two parts, values the sensor marked as not valid are none |
| option `type` (`getSamples`, `setObserver`) | sample type | `type` | done, differs | Required. Theirs defaults to Walking, which reads steps. | unit: appleOptionsNameTheQuantityAndUnit |

## Observers and background delivery

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `initStepCountObserver` (`.m:76`) | `HKObserverQuery` | Exact 2 live reads; Exact 3 `healthChanged` | built, not proved | Deprecated in their docs. Ours has no event name; reads refresh while the app runs. | Only weight: in the Swift core, and through `healthChanged` in the Exact 3 example. Not through Exact 2. Passed: storecheck: a new weight is announced; and only its type is named. unit: watchingTakesHealthKitIdentifiers |
| `setObserver` (`.m:256`) | `HKObserverQuery` | Exact 2 live reads; Exact 3 `healthChanged` | built, not proved | Deprecated in their docs. Same as above. | Only weight: in the Swift core, and through `healthChanged` in the Exact 3 example. Not through Exact 2. Passed: storecheck: a new weight is announced; and only its type is named. unit: watchingTakesHealthKitIdentifiers |
| observer `ActiveEnergyBurned` | `HKObserverQuery` | change of `activeEnergy` | built, not proved | Foreground only. | No check watches this type. |
| observer `BasalEnergyBurned` | `HKObserverQuery` | change of `basalEnergy` | built, not proved | Foreground only. | No check watches this type. |
| observer `Cycling` | `HKObserverQuery` | change of `distanceCycling` | built, not proved | Foreground only. | No check watches this type. |
| observer `HeartRate` | `HKObserverQuery` | change of `heartRate` | built, not proved | Foreground only. | No check watches this type. |
| observer `HeartRateVariabilitySDNN` | `HKObserverQuery` | change of `heartRateVariability` | built, not proved | Foreground only. | No check watches this type. |
| observer `RestingHeartRate` | `HKObserverQuery` | change of `restingHeartRate` | built, not proved | Foreground only. | No check watches this type. |
| observer `Running` | `HKObserverQuery` | change of `distance` | built, not proved | Foreground only. | No check watches this type. |
| observer `StairClimbing` | `HKObserverQuery` | change of `flightsClimbed` | built, not proved | Foreground only. | No check watches this type. |
| observer `StepCount` | `HKObserverQuery` | change of `steps` | built, not proved | Foreground only. | No check watches this type. |
| observer `Swimming` | `HKObserverQuery` | change of `distanceSwimming` | built, not proved | Foreground only. | No check watches this type. |
| observer `Vo2Max` | `HKObserverQuery` | change of `vo2Max` | built, not proved | Foreground only. | No check watches this type. |
| observer `Walking` | `HKObserverQuery` | change of `steps` | built, not proved | Foreground only. | No check watches this type. |
| observer `Workout` | `HKObserverQuery` | change of `workouts` | built, not proved | Foreground only. | No check watches this type. |
| observer `MindfulSession` | `HKObserverQuery` | change of `mindfulMinutes` | built, not proved | Foreground only. Theirs watches workouts under this name (`+Utils.m:200-230`). | No check watches this type. |
| observer `SleepAnalysis` | `HKObserverQuery` | change of `sleep` | built, not proved | Foreground only. Theirs watches workouts under this name (`+Utils.m:200-230`). | No check watches this type. |
| observer `InsulinDelivery` | `HKObserverQuery` | change of `insulin` | built, not proved | Foreground only. | No check watches this type. |
| observer `AllergyRecord` | `HKObserverQuery` on a clinical type | none | not possible | No clinical records. |  |
| observer `ConditionRecord` | `HKObserverQuery` on a clinical type | none | not possible | No clinical records. |  |
| observer `CoverageRecord` | `HKObserverQuery` on a clinical type | none | not possible | No clinical records. |  |
| observer `ImmunizationRecord` | `HKObserverQuery` on a clinical type | none | not possible | No clinical records. |  |
| observer `LabResultRecord` | `HKObserverQuery` on a clinical type | none | not possible | No clinical records. |  |
| observer `MedicationRecord` | `HKObserverQuery` on a clinical type | none | not possible | No clinical records. |  |
| observer `ProcedureRecord` | `HKObserverQuery` on a clinical type | none | not possible | No clinical records. |  |
| observer `VitalSignRecord` | `HKObserverQuery` on a clinical type | none | not possible | No clinical records. |  |
| `initializeBackgroundObservers` (`.m:776`) | `enableBackgroundDelivery`, `HKObserverQuery` | none | not possible | No launch hook for a package or module, so observers cannot be set up at launch. See Sources. |  |
| event `healthKit:<type>:setup:success` | background delivery setup | none | not possible | No launch hook for a package or module, so observers cannot be set up at launch. See Sources. |  |
| event `healthKit:<type>:setup:failure` | background delivery setup | none | not possible | No launch hook for a package or module, so observers cannot be set up at launch. See Sources. |  |
| event `healthKit:<type>:new` | observer handler | Exact 2 live reads; Exact 3 `healthChanged` | built, not proved | Foreground only. No payload in either. | Only weight: in the Swift core, and through `healthChanged` in the Exact 3 example. Not through Exact 2. Passed: storecheck: a new weight is announced; and only its type is named. unit: watchingTakesHealthKitIdentifiers |
| event `healthKit:<type>:failure` | observer error | errors come from reads | different on purpose | No observer error event. |  |
| event `healthKit:<type>:enabled` (`setObserver`) | background delivery setup | none | different on purpose | Part of the deprecated path. No setup step here. |  |
| event `healthKit:<type>:sample` (`setObserver`) | observer handler | Exact 2 live reads; Exact 3 `healthChanged` | built, not proved | Foreground only. | Only weight: in the Swift core, and through `healthChanged` in the Exact 3 example. Not through Exact 2. Passed: storecheck: a new weight is announced; and only its type is named. unit: watchingTakesHealthKitIdentifiers |
| event `change:steps` | observer handler | Exact 2 live reads; Exact 3 `healthChanged` for `steps` | built, not proved | Foreground only. | Only weight: in the Swift core, and through `healthChanged` in the Exact 3 example. Not through Exact 2. Passed: storecheck: a new weight is announced; and only its type is named. unit: watchingTakesHealthKitIdentifiers |

## Expo config plugin

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| plugin `app.plugin.js` | Info.plist, entitlements | grants and purposes | done, differs | Exact has no Expo plugins. Setup is in API.md. | Exact 2. example: state after asking |
| plugin option `healthSharePermission` | `NSHealthShareUsageDescription` | Exact 2 grant lines in `app.ts`; Exact 3 `apple.permissions` in `app.json` | done |  | example: state after asking. example3: status after asking |
| plugin option `healthUpdatePermission` | `NSHealthUpdateUsageDescription` | Exact 2 grant lines in `app.ts`; Exact 3 `apple.permissions` in `app.json` | done |  | example: write access steps. example3: write access steps |
| default usage texts | both usage keys | your own text | different on purpose | No default text. You write what your app says. |  |
| HealthKit entitlement, on Exact 2 | `com.apple.developer.healthkit` | signed by the build from the grant | built, needs a real iPhone |  | Simulator only; signing for a phone is not tested. Passed: example: state after asking |
| HealthKit entitlement, on Exact 3 | `com.apple.developer.healthkit` | you sign the app yourself | not possible | The Exact 3 builder does not generate it yet. |  |
| plugin option `isClinicalDataEnabled` | `healthkit.access` `health-records` | none | not possible | Needs an entitlement and a usage text that neither Exact line lets a package or module add. See Sources. |  |
| plugin option `healthClinicalDescription` | `NSHealthClinicalHealthRecordsShareUsageDescription` | none | not possible | Needs an entitlement and a usage text that neither Exact line lets a package or module add. See Sources. |  |
| empty `healthkit.access` array, always written | `com.apple.developer.healthkit.access` | none | skipped | It only carries `health-records`. |  |

## Gaps

What react-native-health offers that has no home in our API:

- Clinical records: `getClinicalRecords`, the 8 record permissions and observers, the FHIR result fields, and both clinical plugin options.
- Background delivery: `initializeBackgroundObservers` and the `setup` events. Nothing wakes a closed app.
- The HealthKit entitlement on Exact 3: you sign it yourself.
- Per-source sums in buckets: theirs returns `metadata: [{sourceId, sourceName, quantity}]` on each bucket (`+Queries.m:956-991`). `HealthBucket` has none.
- Bucket lengths outside the `interval` list: `period` takes any number of minutes.
- Route `speedAccuracy`, and the route's own `sourceId`, `sourceName`, `metadata`, `device`, `start` and `end` (`+Queries.m:90-180`). `HealthRoute` has `id` and points.
- ECG `algorithmVersion`: no field. Whether it arrives in `metadata` is not verified.
- The workout `activityId` number for named activities: not promised in API.md.
- `getDateOfBirth` `age`.
- Units `day` and `calorie`.
- `getInfo`.
- Writing number or date metadata values, or keys that start with `HK`.
- A saved workout distance for activities with no matching distance type.
- The `WorkoutRoute` write permission. Theirs has no method that uses it.
- Options with no counterpart: `endDate` on `getAnchoredWorkouts`, and `energyBurnedUnit`, `distanceUnit` and `duration` on `saveWorkout`.
- The `Constants` objects. Our words are typed values in the schema.
- The ECG classification `NotSet`: no word for it.

## Sources

- Why clinical records are not possible: [Exact](https://github.com/expo/exact) 2 at `cc6cd760b5`, `docs/contract-for-agents.md:5582-5587` (a package has no entitlement field), `host/apple/plist.mjs:249-254` (closed list of plist keys), `rules/DEFERRED.md:2124-2127`. Exact 3 at `1a43b50173`, `contract/reference/APP-JSON.md:384` (raw Info.plist and entitlements refused).
- Why background delivery is not possible: Exact 2 `rules/DEFERRED.md:2124-2127` (the grant signs the entitlement, the wake is still out). Exact 3 `contract/reference/APP-JSON.md:154` (no launch modules on iOS). That HealthKit needs the app to run its own observer query: `HKHealthStore.h`, `enableBackgroundDeliveryForType:`.
- Entitlement and usage texts: Exact 2 `docs/reference.md:6309-6320`. Exact 3 `modules/AUTHORING.md:1279-1286`.
