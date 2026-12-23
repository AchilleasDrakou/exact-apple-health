// The known samples of the Checks screen: fixed, synthetic, all in 2019, with the
// expected result written next to each. Expected values are literals worked out by
// hand. Nothing here is computed by the module under test.
import type { HealthSampleInit, RequestHealthAuthorizationOptions } from 'exact-apple-health';

export const APP_ID = 'dev.example.exactapplehealth';
export const ZONE = 'Europe/Paris';
/** Every sample this app writes has a syncId that starts with this. */
export const SYNC = 'eahx.';

export const READ: RequestHealthAuthorizationOptions['read'] = [
  'steps', 'sleep', 'heartRate', 'activeEnergy', 'standTime', 'exerciseTime', 'protein', 'caffeine',
  'mindfulMinutes', 'weight', 'bmi', 'bodyFat', 'bodyTemperature', 'workouts', 'distance', 'water', 'peakFlow',
];
export const WRITE: NonNullable<RequestHealthAuthorizationOptions['write']> = [
  'steps', 'sleep', 'heartRate', 'activeEnergy', 'protein', 'caffeine', 'mindfulMinutes', 'weight', 'bmi',
  'bodyFat', 'bodyTemperature', 'workouts', 'distance', 'water', 'peakFlow',
];

// 2019 in Europe/Paris. CET is UTC+1 (winter), CEST is UTC+2 (31 March 02:00 to 27 October 03:00).
const cet = (month: number, day: number, hour: number, minute = 0) => Date.UTC(2019, month - 1, day, hour - 1, minute);
const cest = (month: number, day: number, hour: number, minute = 0) => Date.UTC(2019, month - 1, day, hour - 2, minute);

/** Holds everything this app writes. Clean up only looks here. */
export const WINDOW = { start: cet(1, 1, 0), end: cet(12, 31, 0) };

function sample(id: string, type: HealthSampleInit['type'], start: number, more: Partial<HealthSampleInit>): HealthSampleInit {
  return { type, start, zone: ZONE, syncId: SYNC + id, syncVersion: 1, ...more };
}
const steps = (id: string, start: number, value: number) =>
  sample(id, 'steps', start, { end: start + 5 * 60_000, value, unit: 'count' });

export const STEPS = [
  steps('steps.jan31', cet(1, 31, 1, 15), 10), // hourly bucket 2 of 31 January
  steps('steps.feb10', cet(2, 10, 12), 100),
  steps('steps.mar01', cet(3, 1, 12), 50),
  steps('steps.spring', cest(3, 31, 12), 230), // the 23 hour day
  steps('steps.apr10a', cest(4, 10, 12), 1200), // 10 April: 1200 + 800 = 2000
  steps('steps.apr10b', cest(4, 10, 15), 800),
  steps('steps.zero', cest(5, 5, 12), 0), // 5 May: a recorded zero. 6 May: nothing
  steps('steps.autumn', cet(10, 27, 12), 250), // the 25 hour day
];
export const EXPECT_STEPS = {
  april10: '2000',
  zeroDay: { date: '2019-05-05', value: '0' },
  emptyDay: { date: '2019-05-06', value: 'no data' },
  spring: { date: '2019-03-31', lengthMs: '82800000', hours: '23', value: '230' },
  autumn: { date: '2019-10-27', lengthMs: '90000000', hours: '25', value: '250' },
  hourly: { start: cet(1, 31, 0), end: cet(1, 31, 3), values: 'no data, 10, no data' },
  // Months from 31 January: 31 Jan, 28 Feb, 31 Mar, 30 Apr, stopping at 1 May.
  monthly: {
    start: cet(1, 31, 0),
    end: cest(5, 1, 0),
    starts: '2019-01-30T23:00, 2019-02-27T23:00, 2019-03-30T23:00, 2019-04-29T22:00',
    lastEnd: '2019-04-30T22:00',
    values: '110, 50, 2230, no data', // 10+100, 50, 230+2000, nothing
  },
};

// One night from this one source, 9 to 10 April.
const sleep = (id: string, category: NonNullable<HealthSampleInit['category']>, start: number, end: number) =>
  sample(`sleep.${id}`, 'sleep', start, { end, category });
export const SLEEP = [
  sleep('inbed', 'inBed', cest(4, 9, 22, 45), cest(4, 10, 7, 5)), // 500 min
  sleep('core1', 'core', cest(4, 9, 23), cest(4, 10, 1)), // 120
  sleep('deep', 'deep', cest(4, 10, 1), cest(4, 10, 2)), // 60
  sleep('rem', 'rem', cest(4, 10, 2), cest(4, 10, 2, 30)), // 30
  sleep('awake', 'awake', cest(4, 10, 2, 30), cest(4, 10, 2, 45)), // 15
  sleep('core2', 'core', cest(4, 10, 2, 45), cest(4, 10, 6)), // 195
  sleep('unspecified', 'unspecified', cest(4, 10, 6), cest(4, 10, 7)), // 60
];
export const EXPECT_SLEEP = {
  sessions: '1',
  date: '2019-04-10',
  span: '2019-04-09T21:00 to 2019-04-10T05:00', // first asleep to last asleep, UTC
  minutes: 'asleep 465, core 315, deep 60, rem 30, unspecified 60, awake 15, inBed 500',
  stages: 'core, deep, rem, awake, core, unspecified',
};
// The raw samples from noon the day before to the end of the day, in UTC.
export const EXPECT_RAW_SLEEP = {
  range: { start: cest(4, 9, 12), end: cest(4, 11, 0) },
  samples: [
    'inBed 2019-04-09T20:45 to 2019-04-10T05:05',
    'core 2019-04-09T21:00 to 2019-04-09T23:00',
    'deep 2019-04-09T23:00 to 2019-04-10T00:00',
    'rem 2019-04-10T00:00 to 2019-04-10T00:30',
    'awake 2019-04-10T00:30 to 2019-04-10T00:45',
    'core 2019-04-10T00:45 to 2019-04-10T04:00',
    'unspecified 2019-04-10T04:00 to 2019-04-10T05:00',
  ].join(', '),
};
export const EXPECT_SOURCE = `Exact Health Example ${APP_ID}`;

const heart = (id: string, start: number, value: number) =>
  sample(`heart.${id}`, 'heartRate', start, { value, unit: 'count/min' });
export const HEART = [heart('a', cest(4, 10, 8), 60), heart('b', cest(4, 10, 9), 70), heart('c', cest(4, 10, 10), 80)];
export const EXPECT_HEART = {
  samples: '60, 70, 80',
  raw: '60 at 2019-04-10T06:00, 70 at 2019-04-10T07:00, 80 at 2019-04-10T08:00',
  minMaxLatest: '60, 80, 80', // the average is time weighted, not checked
};

export const ENERGY = [
  sample('energy.a', 'activeEnergy', cest(4, 10, 9), { end: cest(4, 10, 9, 30), value: 150, unit: 'kcal' }),
  sample('energy.b', 'activeEnergy', cest(4, 10, 18), { end: cest(4, 10, 18, 30), value: 250, unit: 'kcal' }),
  // Crosses midnight: in both days, whole.
  sample('energy.midnight', 'activeEnergy', cest(4, 20, 23, 30), { end: cest(4, 21, 0, 30), value: 120, unit: 'kcal' }),
];
export const EXPECT_ENERGY = {
  april10: '400',
  midnight: '2019-04-20T21:30 to 2019-04-20T22:30', // UTC
};

export const PROTEIN = [
  sample('protein.a', 'protein', cest(4, 10, 8), { value: 30, unit: 'g' }),
  sample('protein.b', 'protein', cest(4, 10, 13), { value: 12.5, unit: 'g' }),
];
export const EXPECT_PROTEIN = '42.5'; // grams

export const CAFFEINE = [
  sample('caffeine.mg', 'caffeine', cest(4, 10, 8), { value: 95, unit: 'mg' }),
  sample('caffeine.g', 'caffeine', cest(4, 10, 14), { value: 0.08, unit: 'g' }),
];
export const EXPECT_CAFFEINE = { mg: '175', g: '0.175' };

export const MINDFUL = [
  sample('mindful.a', 'mindfulMinutes', cest(4, 10, 7), { end: cest(4, 10, 7, 10) }), // 10 min
  sample('mindful.b', 'mindfulMinutes', cest(4, 10, 7, 5), { end: cest(4, 10, 7, 20) }), // 15 min, overlaps a
];
export const EXPECT_MINDFUL = { union: '20', samples: '10, 15' };

export const WEIGHT = [sample('weight', 'weight', cest(4, 10, 8), { value: 70.5, unit: 'kg' })];
export const EXPECT_WEIGHT = '70.5';
export const BMI = [sample('bmi', 'bmi', cest(4, 10, 8), { value: 22.4, unit: 'count' })];
export const EXPECT_BMI = '22.4';
export const BODY_FAT = [sample('bodyfat', 'bodyFat', cest(4, 10, 8), { value: 18.5, unit: 'percent' })];
export const EXPECT_BODY_FAT = { percent: '18.5', fraction: '0.185' };

export const TEMPERATURE = [
  sample('temp.c', 'bodyTemperature', cest(4, 10, 8), { value: 36.6, unit: 'degC' }),
  sample('temp.f', 'bodyTemperature', cest(4, 10, 20), { value: 98.6, unit: 'degF' }),
];
export const EXPECT_TEMPERATURE = { degC: '36.6, 37', degF: '97.88, 98.6' };

/** One group per write type, saved in one call each. */
export const KNOWN = [
  { type: 'steps', samples: STEPS },
  { type: 'sleep', samples: SLEEP },
  { type: 'heartRate', samples: HEART },
  { type: 'activeEnergy', samples: ENERGY },
  { type: 'protein', samples: PROTEIN },
  { type: 'caffeine', samples: CAFFEINE },
  { type: 'mindfulMinutes', samples: MINDFUL },
  { type: 'weight', samples: WEIGHT },
  { type: 'bmi', samples: BMI },
  { type: 'bodyFat', samples: BODY_FAT },
  { type: 'bodyTemperature', samples: TEMPERATURE },
] as const;

export const WORKOUT = {
  activity: 'running' as const,
  start: cest(4, 12, 10),
  end: cest(4, 12, 10, 30),
  energy: 300,
  distance: 5000,
  indoor: false,
  zone: ZONE,
  syncId: SYNC + 'workout',
  syncVersion: 1,
};
export const EXPECT_WORKOUT = { date: '2019-04-12', text: 'running, 1800 s, 300 kcal, 5000 m' };

// 2,500 heart rate samples on 10 June. Pairs share a start time, and one pair straddles each 500 boundary.
export const PAGING_RANGE = { start: cest(6, 10, 0), end: cest(6, 11, 0) };
export const PAGING: HealthSampleInit[] = Array.from({ length: 2500 }, (_, i) =>
  sample(`page.${i}`, 'heartRate', PAGING_RANGE.start + Math.floor((i + 1) / 2) * 20_000, {
    value: 60 + (i % 40),
    unit: 'count/min',
  }),
);
export const EXPECT_PAGING = '2500 samples, 2500 ids, 2500 syncIds';

// Retry with the same and a higher syncVersion.
export const WATER_RANGE = { start: cest(4, 15, 0), end: cest(4, 16, 0) };
const water = (value: number, syncVersion: number) =>
  sample('water', 'water', cest(4, 15, 12), { value, unit: 'mL', syncVersion });
export const RETRY = [
  { id: 'first', name: 'version 1 saved', save: water(100, 1), expect: '100' },
  { id: 'same', name: 'same version again replaces it', save: water(200, 1), expect: '200' },
  { id: 'higher', name: 'version 2 replaces it', save: water(300, 2), expect: '300' },
];

// Anchored changes use peak flow, which little else records.
const flow = (id: string, start: number, value: number) =>
  sample(`flow.${id}`, 'peakFlow', start, { value, unit: 'L/min' });
export const CHANGE_A = flow('a', cest(4, 16, 9), 400);
export const CHANGE_B = flow('b', cest(4, 16, 10), 410);

/** Every one of these must fail with TypeError, status "invalid". */
export const BAD_UNIT = 'TypeError invalid';
