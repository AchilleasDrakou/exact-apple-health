# Parity with react-native-health 1.19.0

Compared with [react-native-health](https://github.com/agencyenterprise/react-native-health) 1.19.0, commit `84d946aad6f2c3191998c04c84afc01e3f035b4c`, read from its source. Our names are in [API.md](API.md).

**Nothing here is implemented or tested yet.** A row moves to `done` when a test passes, and the test name goes in "Proved by".

| Status | Meaning |
|---|---|
| planned | the same capability, to be built |
| different on purpose | the answer or the shape changes, or we leave it out by choice |
| not possible | Exact gives no way to do it today |
| skipped | no use on current iOS |

## Counts

| Group | planned | different on purpose | not possible | skipped | rows |
|---|---|---|---|---|---|
| Authorization and status | 4 | 2 | 0 | 0 | 6 |
| Activity | 17 | 16 | 0 | 0 | 33 |
| Body | 18 | 1 | 0 | 0 | 19 |
| Vitals | 22 | 1 | 0 | 0 | 23 |
| Nutrition | 45 | 1 | 0 | 0 | 46 |
| Sleep | 2 | 0 | 0 | 0 | 2 |
| Mindfulness | 2 | 0 | 0 | 0 | 2 |
| Workouts and routes | 3 | 3 | 0 | 0 | 6 |
| Anchored queries | 2 | 2 | 0 | 0 | 4 |
| Writes and deletes | 25 | 11 | 0 | 0 | 36 |
| Characteristics | 3 | 3 | 0 | 0 | 6 |
| Hearing | 4 | 0 | 0 | 0 | 4 |
| Lab results (blood alcohol, glucose, insulin) | 5 | 2 | 0 | 0 | 7 |
| Clinical records | 0 | 0 | 11 | 0 | 11 |
| ECG and heartbeat series | 2 | 3 | 0 | 0 | 5 |
| Units | 22 | 5 | 0 | 1 | 28 |
| Dates, ranges and paging | 5 | 9 | 0 | 0 | 14 |
| Observers and background delivery | 0 | 23 | 11 | 0 | 34 |
| Expo config plugin | 3 | 2 | 3 | 1 | 9 |
| **All** | **184** | **84** | **25** | **2** | **295** |

Of the 91 exported methods: 57 planned, 33 different on purpose, 1 not possible, 0 skipped. All 95 permission names, 25 native unit strings, 24 observer names and 81 activity names are covered.

## Reading the tables

- Source paths are inside their package. `.m:N` is `RCTAppleHealthKit/RCTAppleHealthKit.m`. `+Name.m:N` is `RCTAppleHealthKit/RCTAppleHealthKit+Name.m`.
- A bare HealthKit name such as `BodyMass` is the identifier of that quantity type.
- Three differences apply almost everywhere: times are ms since 1970, the default unit is HealthKit's own, and errors use the words in API.md.

## Authorization and status

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `isAvailable` (`.m:66`) | `isHealthDataAvailable` | `healthStatus(...).available` | planned |  |  |
| `initHealthKit` (`.m:71`) | `requestAuthorization` | `requestHealthAuthorization` | planned | Success means the request finished, not that access was given. Unknown names are refused here; theirs skips them (`+TypesAndPermissions.m:460-490`). On Exact 3 it runs from a press. |  |
| `getAuthStatus` (`.m:558`) | `authorizationStatusForType:` | `healthStatus` | different on purpose | Theirs reports the write status for read types too (`.m:741-757`); `HKDefines.h:76-88` describes saving only. Ours says `prompt` or `unknown` for reads, with the type name on each answer. |  |
| `getInfo` (`.m:534`) | none | none | different on purpose | Left out. It returns the library's own name and author. |  |
| option `permissions.read` | object types | `read` | planned |  |  |
| option `permissions.write` | sample types | `write` | planned |  |  |

## Activity

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getStepCount` (`.m:232`) | StepCount; `HKStatisticsQuery` | `healthStatistics` `steps` with `date` | different on purpose | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). |  |
| `getDistanceWalkingRunning` (`.m:280`) | DistanceWalkingRunning; `HKStatisticsQuery` | `healthStatistics` `distance` with `date` | different on purpose | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). |  |
| `getDistanceCycling` (`.m:292`) | DistanceCycling; `HKStatisticsQuery` | `healthStatistics` `distanceCycling` with `date` | different on purpose | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). |  |
| `getDistanceSwimming` (`.m:304`) | DistanceSwimming; `HKStatisticsQuery` | `healthStatistics` `distanceSwimming` with `date` | different on purpose | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). |  |
| `getFlightsClimbed` (`.m:316`) | FlightsClimbed; `HKStatisticsQuery` | `healthStatistics` `flightsClimbed` with `date` | different on purpose | No data is none here. Theirs returns 0 (`+Queries.m:756-757`). |  |
| `getDailyStepCountSamples` (`.m:262`) | StepCount; `HKStatisticsCollectionQuery` | `healthStatistics` `steps` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. |  |
| `getDailyDistanceWalkingRunningSamples` (`.m:286`) | DistanceWalkingRunning; `HKStatisticsCollectionQuery` | `healthStatistics` `distance` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. |  |
| `getDailyDistanceCyclingSamples` (`.m:298`) | DistanceCycling; `HKStatisticsCollectionQuery` | `healthStatistics` `distanceCycling` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. |  |
| `getDailyDistanceSwimmingSamples` (`.m:310`) | DistanceSwimming; `HKStatisticsCollectionQuery` | `healthStatistics` `distanceSwimming` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. |  |
| `getDailyFlightsClimbedSamples` (`.m:322`) | FlightsClimbed; `HKStatisticsCollectionQuery` | `healthStatistics` `flightsClimbed` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. |  |
| `getActiveEnergyBurned` (`.m:396`) | ActiveEnergyBurned; `HKStatisticsCollectionQuery` | `healthStatistics` `activeEnergy` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. |  |
| `getBasalEnergyBurned` (`.m:402`) | BasalEnergyBurned; `HKStatisticsCollectionQuery` | `healthStatistics` `basalEnergy` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. |  |
| `getAppleExerciseTime` (`.m:408`) | AppleExerciseTime; `HKStatisticsCollectionQuery` | `healthStatistics` `exerciseTime` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. Their default unit is seconds, ours minutes. |  |
| `getAppleStandTime` (`.m:414`) | AppleStandTime; `HKStatisticsCollectionQuery` | `healthStatistics` `standTime` with `interval` | different on purpose | Theirs defaults to 60 minute buckets from `startDate` and drops empty ones (`+Queries.m:917-955`). Ours takes a listed `interval` and keeps empty buckets as none. No per-source split. Their default unit is seconds, ours minutes. |  |
| `getSamples` (`.m:238`) | quantity or workout; `HKSampleQuery` | `healthSamples` or `healthWorkouts` | different on purpose | One name for two shapes is split. `tracked` becomes `manual`. An open `start` means all history; theirs defaults it to now. |  |
| `getActivitySummary` (`.m:594`) | activitySummaryType; `HKActivitySummaryQuery` | `healthActivityRings` | different on purpose | Takes `fromDate` and `toDate`. Rows have dates; theirs have none (`+Queries.m:1211-1228`). |  |
| permission `Steps` (read, write; `+TypesAndPermissions.m:58, 293`) | StepCount | `steps` (read, write) | planned | One word for both names. |  |
| permission `StepCount` (read, write; `+TypesAndPermissions.m:60, 295`) | StepCount | `steps` (read, write) | planned | One word for both names. |  |
| permission `DistanceWalkingRunning` (read, write; `+TypesAndPermissions.m:62, 297`) | DistanceWalkingRunning | `distance` (read, write) | planned |  |  |
| permission `RunningSpeed` (read, write; `+TypesAndPermissions.m:64, 299`) | RunningSpeed | `runningSpeed` (read, write) | planned | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. |  |
| permission `DistanceCycling` (read, write; `+TypesAndPermissions.m:70, 305`) | DistanceCycling | `distanceCycling` (read, write) | planned |  |  |
| permission `DistanceSwimming` (read, write; `+TypesAndPermissions.m:72, 307`) | DistanceSwimming | `distanceSwimming` (read, write) | planned |  |  |
| permission `BasalEnergyBurned` (read, write; `+TypesAndPermissions.m:74, 309`) | BasalEnergyBurned | `basalEnergy` (read, write) | planned |  |  |
| permission `ActiveEnergyBurned` (read, write; `+TypesAndPermissions.m:76, 311`) | ActiveEnergyBurned | `activeEnergy` (read, write) | planned |  |  |
| permission `FlightsClimbed` (read, write; `+TypesAndPermissions.m:78, 313`) | FlightsClimbed | `flightsClimbed` (read, write) | planned |  |  |
| permission `NikeFuel` (read; `+TypesAndPermissions.m:80`) | NikeFuel | `nikeFuel` (read) | planned | Theirs has the permission but no method. Ours reads samples. |  |
| permission `AppleStandTime` (read; `+TypesAndPermissions.m:82`) | AppleStandTime | `standTime` (read) | planned |  |  |
| permission `AppleExerciseTime` (read; `+TypesAndPermissions.m:84`) | AppleExerciseTime | `exerciseTime` (read) | planned |  |  |
| permission `RunningPower` (read, write; `+TypesAndPermissions.m:86, 315`) | RunningPower | `runningPower` (read, write) | planned | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. |  |
| permission `RunningStrideLength` (read, write; `+TypesAndPermissions.m:92, 321`) | RunningStrideLength | `runningStrideLength` (read, write) | planned | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. |  |
| permission `RunningVerticalOscillation` (read, write; `+TypesAndPermissions.m:98, 327`) | RunningVerticalOscillation | `runningVerticalOscillation` (read, write) | planned | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. |  |
| permission `RunningGroundContactTime` (read, write; `+TypesAndPermissions.m:104, 333`) | RunningGroundContactTime | `runningGroundContactTime` (read, write) | planned | Theirs has the permission but no method. Ours reads and writes samples. iOS 16. |  |
| permission `ActivitySummary` (read; `+TypesAndPermissions.m:244`) | activitySummaryType | `activityRings` (read) | planned |  |  |

## Body

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getLatestWeight` (`.m:100`) | BodyMass; `HKSampleQuery` | `healthSamples` `weight`, `order: "newest", limit: 1` | planned | Their default unit is `lb`, ours `kg`. |  |
| `getWeightSamples` (`.m:106`) | BodyMass; `HKSampleQuery` | `healthSamples` `weight` | planned | Their default unit is `lb`, ours `kg`. |  |
| `getLatestHeight` (`.m:118`) | Height; `HKSampleQuery` | `healthSamples` `height`, `order: "newest", limit: 1` | planned | Their default unit is `in`, ours `m`. |  |
| `getHeightSamples` (`.m:124`) | Height; `HKSampleQuery` | `healthSamples` `height` | planned | Their default unit is `in`, ours `m`. |  |
| `getLatestWaistCircumference` (`.m:136`) | WaistCircumference; `HKSampleQuery` | `healthSamples` `waistCircumference`, `order: "newest", limit: 1` | planned | Their default unit is `in`, ours `m`. |  |
| `getWaistCircumferenceSamples` (`.m:142`) | WaistCircumference; `HKSampleQuery` | `healthSamples` `waistCircumference` | planned | Their default unit is `in`, ours `m`. |  |
| `getLatestLeanBodyMass` (`.m:214`) | LeanBodyMass; `HKSampleQuery` | `healthSamples` `leanBodyMass`, `order: "newest", limit: 1` | planned | Their default unit is `lb`, ours `kg`. |  |
| `getLeanBodyMassSamples` (`.m:220`) | LeanBodyMass; `HKSampleQuery` | `healthSamples` `leanBodyMass` | planned | Their default unit is `lb`, ours `kg`. |  |
| `getLatestBmi` (`.m:172`) | BodyMassIndex; `HKSampleQuery` | `healthSamples` `bmi`, `order: "newest", limit: 1` | planned |  |  |
| `getBmiSamples` (`.m:178`) | BodyMassIndex; `HKSampleQuery` | `healthSamples` `bmi` | planned |  |  |
| `getLatestBodyFatPercentage` (`.m:190`) | BodyFatPercentage; `HKSampleQuery` | `healthSamples` `bodyFat`, `order: "newest", limit: 1` | planned | Both answer 0 to 100 (`+Methods_Body.m:422`). |  |
| `getBodyFatPercentageSamples` (`.m:196`) | BodyFatPercentage; `HKSampleQuery` | `healthSamples` `bodyFat` | different on purpose | Theirs answers 0 to 1 here (`+Methods_Body.m:440`). Ours is 0 to 100, or `unit: "fraction"`. |  |
| permission `Height` (read, write; `+TypesAndPermissions.m:21, 272`) | Height | `height` (read, write) | planned |  |  |
| permission `Weight` (read, write; `+TypesAndPermissions.m:23, 278`) | BodyMass | `weight` (read, write) | planned | One word for both names. |  |
| permission `BodyMass` (read, write; `+TypesAndPermissions.m:38, 280`) | BodyMass | `weight` (read, write) | planned | One word for both names. |  |
| permission `WaistCircumference` (read, write; `+TypesAndPermissions.m:33, 276`) | WaistCircumference | `waistCircumference` (read, write) | planned |  |  |
| permission `BodyFatPercentage` (read, write; `+TypesAndPermissions.m:40, 282`) | BodyFatPercentage | `bodyFat` (read, write) | planned |  |  |
| permission `BodyMassIndex` (read, write; `+TypesAndPermissions.m:42, 284`) | BodyMassIndex | `bmi` (read, write) | planned |  |  |
| permission `LeanBodyMass` (read, write; `+TypesAndPermissions.m:44, 286`) | LeanBodyMass | `leanBodyMass` (read, write) | planned |  |  |

## Vitals

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getLatestPeakFlow` (`.m:154`) | PeakExpiratoryFlowRate; `HKSampleQuery` | `healthSamples` `peakFlow`, `order: "newest", limit: 1` | planned |  |  |
| `getPeakFlowSamples` (`.m:160`) | PeakExpiratoryFlowRate; `HKSampleQuery` | `healthSamples` `peakFlow` | planned |  |  |
| `getHeartRateSamples` (`.m:378`) | HeartRate; `HKSampleQuery` | `healthSamples` `heartRate` | planned |  |  |
| `getRestingHeartRate` (`.m:384`) | RestingHeartRate; `HKSampleQuery` | `healthSamples` `restingHeartRate` | planned | Same data as `getRestingHeartRateSamples`. |  |
| `getRestingHeartRateSamples` (`.m:456`) | RestingHeartRate; `HKSampleQuery` | `healthSamples` `restingHeartRate` | planned |  |  |
| `getWalkingHeartRateAverage` (`.m:390`) | WalkingHeartRateAverage; `HKSampleQuery` | `healthSamples` `walkingHeartRateAverage` | planned |  |  |
| `getHeartRateVariabilitySamples` (`.m:444`) | HeartRateVariabilitySDNN; `HKSampleQuery` | `healthSamples` `heartRateVariability` | planned | Theirs is fixed to seconds (`+Methods_Vitals.m:153`). Ours defaults to `ms`; pass `unit: "s"`. |  |
| `getVo2MaxSamples` (`.m:420`) | VO2Max; `HKSampleQuery` | `healthSamples` `vo2Max` | planned |  |  |
| `getBodyTemperatureSamples` (`.m:426`) | BodyTemperature; `HKSampleQuery` | `healthSamples` `bodyTemperature` | planned | Both default to Celsius on read. |  |
| `getRespiratoryRateSamples` (`.m:438`) | RespiratoryRate; `HKSampleQuery` | `healthSamples` `respiratoryRate` | planned |  |  |
| `getOxygenSaturationSamples` (`.m:462`) | OxygenSaturation; `HKSampleQuery` | `healthSamples` `oxygenSaturation` | different on purpose | Theirs answers 0 to 1. Ours is 0 to 100, or `unit: "fraction"`. |  |
| `getBloodPressureSamples` (`.m:432`) | BloodPressure correlation | `healthSamples` `bloodPressure` | planned | Both numbers come in `parts`. Ours also gives id and source. |  |
| permission `PeakFlow` (read, write; `+TypesAndPermissions.m:31, 274`) | PeakExpiratoryFlowRate | `peakFlow` (read, write) | planned |  |  |
| permission `HeartRate` (read, write; `+TypesAndPermissions.m:196, 452`) | HeartRate | `heartRate` (read, write) | planned |  |  |
| permission `WalkingHeartRateAverage` (read; `+TypesAndPermissions.m:198`) | WalkingHeartRateAverage | `walkingHeartRateAverage` (read) | planned |  |  |
| permission `RestingHeartRate` (read; `+TypesAndPermissions.m:200`) | RestingHeartRate | `restingHeartRate` (read) | planned |  |  |
| permission `HeartRateVariability` (read; `+TypesAndPermissions.m:202`) | HeartRateVariabilitySDNN | `heartRateVariability` (read) | planned |  |  |
| permission `Vo2Max` (read; `+TypesAndPermissions.m:206`) | VO2Max | `vo2Max` (read) | planned |  |  |
| permission `BodyTemperature` (read, write; `+TypesAndPermissions.m:208, 288`) | BodyTemperature | `bodyTemperature` (read, write) | planned |  |  |
| permission `BloodPressureSystolic` (read; `+TypesAndPermissions.m:210`) | BloodPressureSystolic | `bloodPressure` (read, write) | planned | Ask for `bloodPressure`, read as `bloodPressureSystolic`. |  |
| permission `BloodPressureDiastolic` (read; `+TypesAndPermissions.m:212`) | BloodPressureDiastolic | `bloodPressure` (read, write) | planned | Ask for `bloodPressure`, read as `bloodPressureDiastolic`. |  |
| permission `RespiratoryRate` (read; `+TypesAndPermissions.m:214`) | RespiratoryRate | `respiratoryRate` (read) | planned |  |  |
| permission `OxygenSaturation` (read; `+TypesAndPermissions.m:216`) | OxygenSaturation | `oxygenSaturation` (read) | planned |  |  |

## Nutrition

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getEnergyConsumedSamples` (`.m:328`) | DietaryEnergyConsumed; `HKSampleQuery` | `healthSamples` `dietaryEnergy` | planned |  |  |
| `getProteinSamples` (`.m:333`) | DietaryProtein; `HKSampleQuery` | `healthSamples` `protein` | planned |  |  |
| `getFiberSamples` (`.m:338`) | DietaryFiber; `HKSampleQuery` | `healthSamples` `fiber` | planned |  |  |
| `getTotalFatSamples` (`.m:343`) | DietaryFatTotal; `HKSampleQuery` | `healthSamples` `fatTotal` | planned |  |  |
| `getCarbohydratesSamples` (`.m:480`) | DietaryCarbohydrates; `HKSampleQuery` | `healthSamples` `carbohydrates` | planned |  |  |
| `getWater` (`.m:360`) | DietaryWater; `HKStatisticsQuery` | `healthStatistics` `water` with `date` | different on purpose | Theirs is fixed to litres, ours defaults to `mL`. No data is none. |  |
| `getWaterSamples` (`.m:372`) | DietaryWater; `HKSampleQuery` | `healthSamples` `water` | planned | Theirs is fixed to litres; pass `unit: "L"`. |  |
| permission `Biotin` (read, write; `+TypesAndPermissions.m:113, 342`); `saveFood` key `biotin` | DietaryBiotin | `biotin` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Caffeine` (read, write; `+TypesAndPermissions.m:115, 344`); `saveFood` key `caffeine` | DietaryCaffeine | `caffeine` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Calcium` (read, write; `+TypesAndPermissions.m:117, 346`); `saveFood` key `calcium` | DietaryCalcium | `calcium` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Carbohydrates` (read, write; `+TypesAndPermissions.m:119, 348`); `saveFood` key `carbohydrates` | DietaryCarbohydrates | `carbohydrates` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Chloride` (read, write; `+TypesAndPermissions.m:121, 350`); `saveFood` key `chloride` | DietaryChloride | `chloride` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Cholesterol` (read, write; `+TypesAndPermissions.m:123, 352`); `saveFood` key `cholesterol` | DietaryCholesterol | `cholesterol` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Copper` (read, write; `+TypesAndPermissions.m:125, 354`); `saveFood` key `copper` | DietaryCopper | `copper` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `EnergyConsumed` (read, write; `+TypesAndPermissions.m:127, 356`); `saveFood` key `energy` | DietaryEnergyConsumed | `dietaryEnergy` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `FatMonounsaturated` (read, write; `+TypesAndPermissions.m:129, 358`); `saveFood` key `fatMonounsaturated` | DietaryFatMonounsaturated | `fatMonounsaturated` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `FatPolyunsaturated` (read, write; `+TypesAndPermissions.m:131, 360`); `saveFood` key `fatPolyunsaturated` | DietaryFatPolyunsaturated | `fatPolyunsaturated` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `FatSaturated` (read, write; `+TypesAndPermissions.m:133, 362`); `saveFood` key `fatSaturated` | DietaryFatSaturated | `fatSaturated` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `FatTotal` (read, write; `+TypesAndPermissions.m:135, 364`); `saveFood` key `fatTotal` | DietaryFatTotal | `fatTotal` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Fiber` (read, write; `+TypesAndPermissions.m:137, 366`); `saveFood` key `fiber` | DietaryFiber | `fiber` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Folate` (read, write; `+TypesAndPermissions.m:139, 368`); `saveFood` key `folate` | DietaryFolate | `folate` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Iodine` (read, write; `+TypesAndPermissions.m:141, 370`); `saveFood` key `iodine` | DietaryIodine | `iodine` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Iron` (read, write; `+TypesAndPermissions.m:143, 372`); `saveFood` key `iron` | DietaryIron | `iron` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Magnesium` (read, write; `+TypesAndPermissions.m:145, 374`); `saveFood` key `magnesium` | DietaryMagnesium | `magnesium` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Manganese` (read, write; `+TypesAndPermissions.m:147, 376`); `saveFood` key `manganese` | DietaryManganese | `manganese` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Molybdenum` (read, write; `+TypesAndPermissions.m:149, 378`); `saveFood` key `molybdenum` | DietaryMolybdenum | `molybdenum` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Niacin` (read, write; `+TypesAndPermissions.m:151, 380`); `saveFood` key `niacin` | DietaryNiacin | `niacin` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `PantothenicAcid` (read, write; `+TypesAndPermissions.m:153, 382`); `saveFood` key `pantothenicAcid` | DietaryPantothenicAcid | `pantothenicAcid` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Phosphorus` (read, write; `+TypesAndPermissions.m:155, 384`); `saveFood` key `phosphorus` | DietaryPhosphorus | `phosphorus` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Potassium` (read, write; `+TypesAndPermissions.m:157, 386`); `saveFood` key `potassium` | DietaryPotassium | `potassium` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Protein` (read, write; `+TypesAndPermissions.m:159, 388`); `saveFood` key `protein` | DietaryProtein | `protein` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Riboflavin` (read, write; `+TypesAndPermissions.m:161, 390`); `saveFood` key `riboflavin` | DietaryRiboflavin | `riboflavin` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Selenium` (read, write; `+TypesAndPermissions.m:163, 392`); `saveFood` key `selenium` | DietarySelenium | `selenium` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Sodium` (read, write; `+TypesAndPermissions.m:165, 394`); `saveFood` key `sodium` | DietarySodium | `sodium` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Sugar` (read, write; `+TypesAndPermissions.m:167, 396`); `saveFood` key `sugar` | DietarySugar | `sugar` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Thiamin` (read, write; `+TypesAndPermissions.m:169, 398`); `saveFood` key `thiamin` | DietaryThiamin | `thiamin` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `VitaminA` (read, write; `+TypesAndPermissions.m:171, 400`); `saveFood` key `vitaminA` | DietaryVitaminA | `vitaminA` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `VitaminB12` (read, write; `+TypesAndPermissions.m:173, 402`); `saveFood` key `vitaminB12` | DietaryVitaminB12 | `vitaminB12` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `VitaminB6` (read, write; `+TypesAndPermissions.m:175, 404`); `saveFood` key `vitaminB6` | DietaryVitaminB6 | `vitaminB6` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `VitaminC` (read, write; `+TypesAndPermissions.m:177, 406`); `saveFood` key `vitaminC` | DietaryVitaminC | `vitaminC` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `VitaminD` (read, write; `+TypesAndPermissions.m:179, 408`); `saveFood` key `vitaminD` | DietaryVitaminD | `vitaminD` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `VitaminE` (read, write; `+TypesAndPermissions.m:181, 410`); `saveFood` key `vitaminE` | DietaryVitaminE | `vitaminE` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `VitaminK` (read, write; `+TypesAndPermissions.m:183, 412`); `saveFood` key `vitaminK` | DietaryVitaminK | `vitaminK` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Zinc` (read, write; `+TypesAndPermissions.m:185, 414`); `saveFood` key `zinc` | DietaryZinc | `zinc` (read, write) | planned | Also a `parts` entry of `food`. |  |
| permission `Water` (read, write; `+TypesAndPermissions.m:187, 416`) | DietaryWater | `water` (read, write) | planned |  |  |
| `getWaterSamples` option `includeManuallyAdded` | predicate | `includeManual` | planned | Theirs reads it and ignores it. Ours applies it. |  |

## Sleep

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getSleepSamples` (`.m:528`) | SleepAnalysis; `HKSampleQuery` | `healthSamples` `sleep`, or `healthSleep` | planned | Raw stages in `healthSamples`. `healthSleep` adds whole sessions. Category words are lower camel case. |  |
| permission `SleepAnalysis` (read, write; `+TypesAndPermissions.m:223, 425`) | SleepAnalysis (category) | `sleep` (read, write) | planned |  |  |

## Mindfulness

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getMindfulSession` (`.m:540`) | MindfulSession; `HKSampleQuery` | `healthSamples` or `healthStatistics` `mindfulMinutes` | planned | Ours also gives id and source. Totals join overlapping sessions. |  |
| permission `MindfulSession` (read, write; `+TypesAndPermissions.m:230, 430`) | MindfulSession (category) | `mindfulMinutes` (read, write) | planned |  |  |

## Workouts and routes

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getWorkoutRouteSamples` (`.m:250`) | workoutRoute; `HKWorkoutRouteQuery` | `healthRoute` | different on purpose | Paged points. Adds horizontal and vertical accuracy and course. Speed accuracy and route level fields are missing, see Gaps. |  |
| permission `Workout` (read, write; `+TypesAndPermissions.m:232, 435`) | workoutType | `workouts` (read, write) | planned |  |  |
| permission `WorkoutRoute` (read, write; `+TypesAndPermissions.m:234, 440`) | workoutRouteType | `workoutRoutes` (read) | different on purpose | Write is not offered. Neither library has a method that writes it. |  |
| activity names: 78 in `Constants.Activities` plus `DanceInspiredTraining`, `MixedMetabolicCardioTraining`, `Other` (`+TypesAndPermissions.m:508-593`) | `HKWorkoutActivityType` | same names in lower camel case | planned | All 81 are in our `activity` list, which also has `swimBikeRun`, `transition`, `underwaterDiving`. |  |
| result `activityId`, `activityName` | `HKWorkoutActivityType` | `activity`, `apple.activityType` | different on purpose | `activity` is the name. The number is documented for `other` only. |  |
| enum `EventType` (8 workout event names) | `HKWorkoutEventType` | `events[].type` | planned | Lower camel case. `pause or resume request` is `pauseOrResumeRequest`. |  |

## Anchored queries

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getAnchoredWorkouts` (`.m:244`) | workout; `HKAnchoredObjectQuery` | `healthChanges` `workouts` | planned | Also reports deletions, which theirs drops (`+Queries.m:500-577`). |  |
| option `anchor` | `HKQueryAnchor` | `after`, `next` | different on purpose | Our cursor is our own format. A stored anchor from theirs is not accepted. |  |
| `getAnchoredWorkouts` option `endDate` | predicate | none | different on purpose | `healthChanges` takes `start` only, so new data is never cut off. |  |
| `getAnchoredWorkouts` option `startDate` | predicate | `start` | planned | First call only; it is kept inside `next`. |  |

## Writes and deletes

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `saveWeight` (`.m:112`) | BodyMass | `saveHealthSamples` `weight` | planned | Ours needs `unit`; their default is `pound`. |  |
| `saveHeight` (`.m:130`) | Height | `saveHealthSamples` `height` | planned | Ours needs `unit`; their default is `inch`. |  |
| `saveWaistCircumference` (`.m:148`) | WaistCircumference | `saveHealthSamples` `waistCircumference` | planned | Ours needs `unit`; their default is `inch`. |  |
| `savePeakFlow` (`.m:166`) | PeakExpiratoryFlowRate | `saveHealthSamples` `peakFlow` | planned | Ours needs `unit`; their default is L/min. |  |
| `saveBmi` (`.m:184`) | BodyMassIndex | `saveHealthSamples` `bmi` | planned | Unit is `count`. |  |
| `saveBodyFatPercentage` (`.m:202`) | BodyFatPercentage | `saveHealthSamples` `bodyFat` | planned | 0 to 100 in both, with `unit: "percent"`. Ours returns ids. |  |
| `saveBodyTemperature` (`.m:208`) | BodyTemperature | `saveHealthSamples` `bodyTemperature` | planned | Ours needs `unit`; their default is `fahrenheit`. |  |
| `saveLeanBodyMass` (`.m:226`) | LeanBodyMass | `saveHealthSamples` `leanBodyMass` | planned | Ours needs `unit`; their default is `pound`. |  |
| `saveSteps` (`.m:268`) | StepCount | `saveHealthSamples` `steps` | planned | Unit is `count`. |  |
| `saveWalkingRunningDistance` (`.m:274`) | DistanceWalkingRunning | `saveHealthSamples` `distance` | planned | Ours needs `unit`; their default is `meter`. |  |
| `saveHeartRateSample` (`.m:366`) | HeartRate | `saveHealthSamples` `heartRate` | planned | Ours needs `unit`; their default is `bpm`. |  |
| `saveBloodAlcoholContent` (`.m:576`) | BloodAlcoholContent | `saveHealthSamples` `bloodAlcohol` | different on purpose | Theirs takes a fraction under `percent` (`+Methods_LabTests.m:79`). Ours takes `percent` 0 to 100, or `fraction`. |  |
| `saveWater` (`.m:354`) | DietaryWater | `saveHealthSamples` `water` | planned | Ours needs `unit`; their default is litres. |  |
| `saveMindfulSession` (`.m:546`) | MindfulSession | `saveHealthSamples` `mindfulMinutes` | planned | Needs `start` and `end`, takes no value. |  |
| `saveFood` (`.m:348`) | Food correlation | `saveHealthSamples` `food` | planned | Needs `name` and at least one part. The meal goes in `metadata` under your key. Returns ids. |  |
| `saveBloodGlucoseSample` (`.m:516`) | BloodGlucose | `saveHealthSamples` `bloodGlucose` | planned | Ours needs `unit`; their default is mmol/L. Meal time is `category`. |  |
| `saveCarbohydratesSample` (`.m:504`) | DietaryCarbohydrates | `saveHealthSamples` `carbohydrates` | planned | Ours needs `unit`; their default is `gram`. |  |
| `saveInsulinDeliverySample` (`.m:492`) | InsulinDelivery | `saveHealthSamples` `insulin` | planned | Unit `IU`. Delivery reason is `category` `basal` or `bolus`. |  |
| `deleteBloodGlucoseSample` (`.m:522`) | BloodGlucose; delete objects | `deleteHealthSamples` `bloodGlucose` | planned | Takes a list of ids and deletes only what your app saved. Returns a count. |  |
| `deleteCarbohydratesSample` (`.m:510`) | DietaryCarbohydrates; delete objects | `deleteHealthSamples` `carbohydrates` | planned | Takes a list of ids and deletes only what your app saved. Returns a count. |  |
| `deleteInsulinDeliverySample` (`.m:498`) | InsulinDelivery; delete objects | `deleteHealthSamples` `insulin` | planned | Takes a list of ids and deletes only what your app saved. Returns a count. |  |
| `saveWorkout` (`.m:552`) | workout | `saveHealthWorkout` | different on purpose | `activity` is required; theirs falls back to American football (`+Methods_Workout.m:127`). Returns an id that may be none. |  |
| `saveWorkout` option `type` | workout | `activity` | different on purpose | Required, no default. |  |
| `saveWorkout` option `startDate` | workout | `start` | planned | Required in both. |  |
| `saveWorkout` option `endDate` | workout | `end` | planned | Required in both. |  |
| `saveWorkout` option `energyBurned` | workout | `energy` | planned | Always kcal. |  |
| `saveWorkout` option `energyBurnedUnit` | workout | none | different on purpose | Fixed to kcal. Convert before saving. |  |
| `saveWorkout` option `distance` | workout | `distance` | different on purpose | Metres. Refused for activities with no matching distance type. |  |
| `saveWorkout` option `distanceUnit` | workout | none | different on purpose | Fixed to metres. |  |
| `saveWorkout` option `duration` | workout | none | different on purpose | Left out. Theirs reads it and does not use it (`+Methods_Workout.m:130`). |  |
| save option `value` | quantity sample | `value` with `unit` | different on purpose | Theirs saves 0 when `value` is missing (`+Utils.m:130-133`). Ours is `invalid`. |  |
| save option `unit` | `HKUnit` | `unit` | different on purpose | Required with a value. No default when writing. |  |
| save option `metadata` (glucose, carbs, insulin) | sample metadata | `metadata[]` | different on purpose | Text values only. Keys that start with `HK` are refused; meal time and delivery reason are `category`. |  |
| `saveFood` option `foodName` | `HKMetadataKeyFoodType` | `name` | planned |  |  |
| `saveFood` option `mealType` | metadata `HKFoodMeal` | `metadata[]` under your key | different on purpose | `HKFoodMeal` is a key theirs made up; keys with `HK` are refused. |  |
| delete argument `id` | object UUID | `type` and `ids[]` | planned | Up to 200 a call. |  |

## Characteristics

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getBiologicalSex` (`.m:82`) | biologicalSex characteristic | `healthProfile().sex` | different on purpose | Not set or unreadable is none. Theirs says `unknown`, also on errors (`+Methods_Characteristic.m`). |  |
| `getBloodType` (`.m:88`) | bloodType characteristic | `healthProfile().bloodType` | different on purpose | Same rule as sex. |  |
| `getDateOfBirth` (`.m:94`) | dateOfBirth characteristic | `healthProfile().birthDate` | different on purpose | `YYYY-MM-DD`. No `age`, since it depends on the day you ask. |  |
| permission `DateOfBirth` (read; `+TypesAndPermissions.m:25`) | dateOfBirth characteristic | `birthDate` (read) | planned |  |  |
| permission `BiologicalSex` (read; `+TypesAndPermissions.m:27`) | biologicalSex characteristic | `sex` (read) | planned |  |  |
| permission `BloodType` (read; `+TypesAndPermissions.m:29`) | bloodType characteristic | `bloodType` (read) | planned |  |  |

## Hearing

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getEnvironmentalAudioExposure` (`.m:582`) | EnvironmentalAudioExposure; `HKSampleQuery` | `healthSamples` `environmentalAudio` | planned | `dBASPL`. |  |
| `getHeadphoneAudioExposure` (`.m:588`) | HeadphoneAudioExposure; `HKSampleQuery` | `healthSamples` `headphoneAudio` | planned | `dBASPL`. |  |
| permission `EnvironmentalAudioExposure` (read; `+TypesAndPermissions.m:50`) | EnvironmentalAudioExposure | `environmentalAudio` (read) | planned |  |  |
| permission `HeadphoneAudioExposure` (read; `+TypesAndPermissions.m:52`) | HeadphoneAudioExposure | `headphoneAudio` (read) | planned |  |  |

## Lab results (blood alcohol, glucose, insulin)

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `getLatestBloodAlcoholContent` (`.m:564`) | BloodAlcoholContent; `HKSampleQuery` | `healthSamples` `bloodAlcohol`, `order: "newest", limit: 1` | different on purpose | Theirs answers 0 to 1. Ours is 0 to 100, or `unit: "fraction"`. |  |
| `getBloodAlcoholContentSamples` (`.m:570`) | BloodAlcoholContent; `HKSampleQuery` | `healthSamples` `bloodAlcohol` | different on purpose | Same scaling difference. |  |
| `getBloodGlucoseSamples` (`.m:474`) | BloodGlucose; `HKSampleQuery` | `healthSamples` `bloodGlucose` | planned | Their default unit is mmol/L, ours `mg/dL`. |  |
| `getInsulinDeliverySamples` (`.m:486`) | InsulinDelivery; `HKSampleQuery` | `healthSamples` `insulin` | planned | `IU`. Adds `basal` or `bolus`. |  |
| permission `BloodAlcoholContent` (read, write; `+TypesAndPermissions.m:239, 449`) | BloodAlcoholContent | `bloodAlcohol` (read, write) | planned |  |  |
| permission `BloodGlucose` (read, write; `+TypesAndPermissions.m:189, 418`) | BloodGlucose | `bloodGlucose` (read, write) | planned |  |  |
| permission `InsulinDelivery` (read, write; `+TypesAndPermissions.m:191, 420`) | InsulinDelivery | `insulin` (read, write) | planned |  |  |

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
| `getElectrocardiogramSamples` (`.m:468`) | electrocardiogramType; `HKElectrocardiogramQuery` | `healthSamples` `electrocardiogram`, then `healthSeries` | different on purpose | List first, voltages by page. Theirs returns every voltage at once. |  |
| `getHeartbeatSeriesSamples` (`.m:450`) | HeartbeatSeries; `HKHeartbeatSeriesQuery` | `healthSamples` `heartbeat`, then `healthSeries` | different on purpose | List first, beats by page. `precededByGap` becomes `gap`. |  |
| enum `ElectrocardiogramClassification` | `HKElectrocardiogramClassification` | `category` | different on purpose | Lower camel case words. There is no `NotSet` word. |  |
| permission `Electrocardiogram` (read; `+TypesAndPermissions.m:218`) | electrocardiogramType | `electrocardiogram` (read) | planned |  |  |
| permission `HeartbeatSeries` (read; `+TypesAndPermissions.m:204`) | HeartbeatSeries | `heartbeat` (read) | planned |  |  |

## Units

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `gram` | gram | `g` | planned | Spelled differently. |  |
| `kg` | gram, kilo | `kg` | planned |  |  |
| `stone` | stone | `st` | planned | Spelled differently. |  |
| `pound` | pound | `lb` | planned | Spelled differently. |  |
| `meter` | meter | `m` | planned | Spelled differently. |  |
| `cm` | meter, centi | `cm` | planned |  |  |
| `inch` | inch | `in` | planned | Spelled differently. |  |
| `mile` | mile | `mi` | planned | Spelled differently. |  |
| `foot` | foot | `ft` | planned | Spelled differently. |  |
| `second` | second | `s` | planned | Spelled differently. |  |
| `minute` | minute | `min` | planned | Spelled differently. |  |
| `hour` | hour | `hr` | planned | Spelled differently. |  |
| `day` | day unit | none | different on purpose | Divide hours by 24. |  |
| `joule` | joule | `J` | planned | Spelled differently. |  |
| `calorie` | `calorieUnit`, deprecated in iOS 11 (`HKUnit.h`) | none; use `kcal` | skipped | A small calorie is a thousandth of a kcal. |  |
| `count` | count | `count` | planned |  |  |
| `percent` (0 to 1) | percentUnit | `fraction` (0 to 1), `percent` (0 to 100) | different on purpose | Theirs means 0 to 1 by `percent`. Ours means 0 to 100. |  |
| `bpm` | count per minute | `count/min` | planned | Spelled differently. |  |
| `fahrenheit` | degF | `degF` | planned | Spelled differently. |  |
| `celsius` | degC | `degC` | planned | Spelled differently. |  |
| `mmhg` | mmHg | `mmHg` | planned | Spelled differently. |  |
| `mmolPerL` | glucose mmol per litre | `mmol/L` | planned | Spelled differently. |  |
| `literPerMinute` | litre per minute | `L/min` | planned | Spelled differently. |  |
| `mgPerdL` | mg per dL | `mg/dL` | planned | Spelled differently. |  |
| `mlPerKgMin` | ml per kg per minute | `ml/(kg*min)` | planned | Spelled differently. |  |
| `kilocalorie` (`Constants.Units`, not handled natively) | kilocalorieUnit | `kcal` | different on purpose | Theirs falls back to the method default, and `saveWorkout` drops the energy (`+Utils.m:272-363, 452-461`). |  |
| unknown unit string | `HKUnit` | failure `invalid` | different on purpose | Theirs silently uses the method default (`+Utils.m:272-363`). |  |
| `Constants.Units`, `Constants.Permissions`, `Constants.Activities`, `Constants.Observers` | none | typed words in the schema | different on purpose | No constants object. Each list is covered row by row here. |  |

## Dates, ranges and paging

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| option `startDate` | sample predicate | `start` | planned | ms since 1970. Some calls can leave it out. |  |
| option `endDate` | sample predicate | `end` | planned | ms since 1970, not included. |  |
| option `date` (day to sum) | day predicate | `date`, `zone` | planned | `YYYY-MM-DD`, in any IANA zone. Theirs takes an instant and uses the device zone (`+Utils.m:109-114`). |  |
| option `date` (instant to save) | sample start | `start` | different on purpose | No default. Theirs uses now. |  |
| date input format `yyyy-MM-ddTHH:mm:ss.SSSZ` | `Date` | number, ms | different on purpose | No date strings to parse (`+Utils.m:67-79`). |  |
| date output strings in device zone | `Date` | number, ms, plus `zone` | different on purpose | `zone` is where the sample was recorded, if the source said. |  |
| range match on sample start only | strict start predicate | overlap | different on purpose | Theirs drops samples that began before the range (`+Utils.m:117-119`). Ours keeps them for samples. |  |
| option `ascending` | sort descriptor | `order` | different on purpose | `oldest` by default, sorted by start. Theirs defaults to newest first, by end date. |  |
| option `limit` | query limit | `limit`, `after` | different on purpose | Always capped, with a default and a next page. Theirs has no default limit. |  |
| option `period` (minutes, default 60) | `NSDateComponents` | `interval` | different on purpose | `PT15M`, `PT30M`, `PT1H`, `P1D`, `P1W`, `P1M` only, or none for one total. |  |
| option `includeManuallyAdded` | predicate on `HKMetadataKeyWasUserEntered` | `includeManual` | planned | Counts everything by default in both. |  |
| option `unit` on reads | `HKUnit` | `unit` | different on purpose | Default is HealthKit's unit for the type. A unit that does not fit is `invalid`. |  |
| option `id` (route) | workout UUID | `id` | planned |  |  |
| option `type` (`getSamples`, `setObserver`) | sample type | `type` | different on purpose | Required. Theirs defaults to Walking, which reads steps. |  |

## Observers and background delivery

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| `initStepCountObserver` (`.m:76`) | `HKObserverQuery` | Exact 2 live reads; Exact 3 `healthChanged` | different on purpose | Deprecated in their docs. Ours has no event name; reads refresh while the app runs. |  |
| `setObserver` (`.m:256`) | `HKObserverQuery` | Exact 2 live reads; Exact 3 `healthChanged` | different on purpose | Deprecated in their docs. Same as above. |  |
| observer `ActiveEnergyBurned` | `HKObserverQuery` | change of `activeEnergy` | different on purpose | Foreground only. |  |
| observer `BasalEnergyBurned` | `HKObserverQuery` | change of `basalEnergy` | different on purpose | Foreground only. |  |
| observer `Cycling` | `HKObserverQuery` | change of `distanceCycling` | different on purpose | Foreground only. |  |
| observer `HeartRate` | `HKObserverQuery` | change of `heartRate` | different on purpose | Foreground only. |  |
| observer `HeartRateVariabilitySDNN` | `HKObserverQuery` | change of `heartRateVariability` | different on purpose | Foreground only. |  |
| observer `RestingHeartRate` | `HKObserverQuery` | change of `restingHeartRate` | different on purpose | Foreground only. |  |
| observer `Running` | `HKObserverQuery` | change of `distance` | different on purpose | Foreground only. |  |
| observer `StairClimbing` | `HKObserverQuery` | change of `flightsClimbed` | different on purpose | Foreground only. |  |
| observer `StepCount` | `HKObserverQuery` | change of `steps` | different on purpose | Foreground only. |  |
| observer `Swimming` | `HKObserverQuery` | change of `distanceSwimming` | different on purpose | Foreground only. |  |
| observer `Vo2Max` | `HKObserverQuery` | change of `vo2Max` | different on purpose | Foreground only. |  |
| observer `Walking` | `HKObserverQuery` | change of `steps` | different on purpose | Foreground only. |  |
| observer `Workout` | `HKObserverQuery` | change of `workouts` | different on purpose | Foreground only. |  |
| observer `MindfulSession` | `HKObserverQuery` | change of `mindfulMinutes` | different on purpose | Foreground only. Theirs watches workouts under this name (`+Utils.m:200-230`). |  |
| observer `SleepAnalysis` | `HKObserverQuery` | change of `sleep` | different on purpose | Foreground only. Theirs watches workouts under this name (`+Utils.m:200-230`). |  |
| observer `InsulinDelivery` | `HKObserverQuery` | change of `insulin` | different on purpose | Foreground only. |  |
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
| event `healthKit:<type>:new` | observer handler | Exact 2 live reads; Exact 3 `healthChanged` | different on purpose | Foreground only. No payload in either. |  |
| event `healthKit:<type>:failure` | observer error | errors come from reads | different on purpose | No observer error event. |  |
| event `healthKit:<type>:enabled` (`setObserver`) | background delivery setup | none | different on purpose | Part of the deprecated path. No setup step here. |  |
| event `healthKit:<type>:sample` (`setObserver`) | observer handler | Exact 2 live reads; Exact 3 `healthChanged` | different on purpose | Foreground only. |  |
| event `change:steps` | observer handler | Exact 2 live reads; Exact 3 `healthChanged` for `steps` | different on purpose | Foreground only. |  |

## Expo config plugin

| react-native-health | HealthKit | Ours | Status | Reason | Proved by |
|---|---|---|---|---|---|
| plugin `app.plugin.js` | Info.plist, entitlements | grants and purposes | different on purpose | Exact has no Expo plugins. Setup is in API.md. |  |
| plugin option `healthSharePermission` | `NSHealthShareUsageDescription` | Exact 2 grant lines in `app.ts`; Exact 3 `apple.permissions` in `app.json` | planned |  |  |
| plugin option `healthUpdatePermission` | `NSHealthUpdateUsageDescription` | Exact 2 grant lines in `app.ts`; Exact 3 `apple.permissions` in `app.json` | planned |  |  |
| default usage texts | both usage keys | your own text | different on purpose | No default text. You write what your app says. |  |
| HealthKit entitlement, on Exact 2 | `com.apple.developer.healthkit` | signed by the build from the grant | planned |  |  |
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
