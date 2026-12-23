import type { Answer, Result, Sources } from './app.contract.d.ts';
import {
  healthSleep,
  healthStatistics,
  healthStatus,
  healthWorkouts,
  requestHealthAuthorization,
  type HealthStatisticsOptions,
} from 'exact-apple-health';
import { READ, WRITE } from './checks.ts';
import { problem, runStep } from './steps.ts';

export const appId = 'dev.example.exactapplehealth'; // as in app.json and checks.ts
export const grants = 'device.health-read purpose.health\ndevice.health-write purpose.healthWrite';

type Item = { id: string; label: string; value: string };
type Query = { date: string; zone: string };

const round = (n: number) => String(Math.round(n * 10) / 10);

// Three different answers: "No data" (nothing visible), a number (0 included),
// and "Not available" (the read itself failed).
async function item(id: string, label: string, read: () => Promise<string | null>): Promise<Item> {
  try {
    return { id, label, value: (await read()) ?? 'No data' };
  } catch (e) {
    return { id, label, value: `Not available (${problem(e)})` };
  }
}

function total(
  query: Query,
  type: NonNullable<HealthStatisticsOptions['type']>,
  label: string,
  suffix: string,
  unit?: string,
): Promise<Item> {
  return item(type, label, async () => {
    const bucket = (await healthStatistics({ ...query, type, unit })).buckets[0];
    return bucket.value == null ? null : `${round(bucket.value)}${suffix}`;
  });
}

// The newest value of the day, for quantities that do not add up.
function latest(
  query: Query,
  type: NonNullable<HealthStatisticsOptions['type']>,
  label: string,
  suffix: string,
): Promise<Item> {
  return item(type, label, async () => {
    const bucket = (await healthStatistics({ ...query, type })).buckets[0];
    const value = bucket.latest ?? bucket.value;
    return value == null ? null : `${round(value)}${suffix}`;
  });
}

async function statusText(): Promise<string> {
  try {
    const status = await healthStatus({ read: READ, write: WRITE });
    if (!status.available) return 'Health is not available on this device.';
    if (status.state === 'prompt') return 'Not connected yet. Press Connect.';
    return 'Asked. Health does not say whether reading was allowed.';
  } catch (e) {
    return `Not available (${problem(e)})`;
  }
}

async function loadDay(at: number, utcOffset: number, zone: string, shift: number): Promise<Result<'loadDay'>> {
  const date = new Date(at + utcOffset * 60_000 + shift * 86_400_000).toISOString().slice(0, 10);
  const query = { date, zone };
  const rows = [
    await total(query, 'steps', 'Steps', ' steps'),
    await item('sleep', 'Sleep', async () => {
      const night = await healthSleep(query);
      const asleep = night.sessions.map((s) => s.asleepMinutes).filter((m): m is number => m != null);
      return asleep.length === 0 ? null : `${round(asleep.reduce((a, b) => a + b, 0))} min asleep`;
    }),
    await item('heartRate', 'Heart rate', async () => {
      const b = (await healthStatistics({ ...query, type: 'heartRate' })).buckets[0];
      if (b.value == null) return null;
      return `${round(b.value)} bpm (${round(b.min ?? b.value)} to ${round(b.max ?? b.value)})`;
    }),
    await total(query, 'activeEnergy', 'Active energy', ' kcal'),
    await total(query, 'standTime', 'Stand time', ' min'),
    await total(query, 'protein', 'Protein', ' g'),
    await total(query, 'caffeine', 'Caffeine', ' mg', 'mg'),
    await total(query, 'mindfulMinutes', 'Mindful minutes', ' min'),
    await latest(query, 'weight', 'Weight', ' kg'),
    await latest(query, 'bmi', 'BMI', ''),
    await latest(query, 'bodyFat', 'Body fat', ' %'),
    await latest(query, 'bodyTemperature', 'Body temperature', ' degC'),
  ];
  let workouts: Item[];
  try {
    const page = await healthWorkouts(query);
    workouts = page.workouts.map((w) => ({
      id: `workout-${w.id}`,
      label: w.activity,
      value: [
        `${round(w.duration / 60)} min`,
        w.energy == null ? 'energy: No data' : `${round(w.energy)} kcal`,
        w.distance == null ? 'distance: No data' : `${round(w.distance)} m`,
      ].join(', '),
    }));
    if (workouts.length === 0) workouts = [{ id: 'workouts', label: '', value: 'No data' }];
  } catch (e) {
    workouts = [{ id: 'workouts', label: '', value: `Not available (${problem(e)})` }];
  }
  return { date, status: await statusText(), rows, workouts };
}

const sources: Sources = {
  loadDay: async ([at, utcOffset, zone, shift]) => loadDay(at, utcOffset, zone, shift),
  connectHealth: async () => {
    try {
      await requestHealthAuthorization({ read: READ, write: WRITE });
      return { message: 'The permission request finished. That does not mean access was given.' };
    } catch (e) {
      return { message: `Could not ask: ${problem(e)}` };
    }
  },
  runStep: async ([name]) => runStep(name),
};

export const answer: Answer = (source, args, store, storage, native) => sources[source](args, store, storage, native);
