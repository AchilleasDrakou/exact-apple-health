// The four steps of the Checks screen.
import {
  deleteHealthSamples,
  healthChanges,
  healthSamples,
  healthSleep,
  healthStatistics,
  healthStatus,
  healthWorkouts,
  requestHealthAuthorization,
  saveHealthSamples,
  saveHealthWorkout,
  type DeleteHealthSamplesOptions,
  type HealthSample,
  type HealthSamplesOptions,
  type HealthStatisticsOptions,
} from 'exact-apple-health';
import * as K from './checks.ts';

type Step = 'ask' | 'write' | 'read' | 'cleanup';
type Line = { id: string; text: string };
type Run = { step: Step; lines: Line[]; passed: number; failed: number; skipped: number };

const results: Partial<Record<Step, Run>> = {};

// Workouts go first: deleting one also deletes the energy and distance saved with it.
const DELETE_ORDER = ['workouts' as const, ...K.WRITE.filter((t) => t !== 'workouts')];

/** The typed error as "name status", for example "TypeError invalid". */
export function problem(e: unknown): string {
  const error = e as { code?: string; message?: string; apple?: { status?: string } };
  if (!error.code) return String(error.message ?? e);
  return error.apple?.status ? `${error.code} ${error.apple.status}` : error.code;
}

const num = (n: number | null | undefined) => (n == null ? 'no data' : String(Math.round(n * 1000) / 1000));
const list = (xs: (number | null)[]) => (xs.length === 0 ? 'no data' : xs.map(num).join(', '));
const utc = (ms: number) => new Date(ms).toISOString().slice(0, 16);

function line(run: Run, id: string, text: string) {
  run.lines.push({ id: `check-line-${run.step}-${id}`, text });
}
async function check(run: Run, id: string, name: string, expected: string, got: () => Promise<string>) {
  let actual: string;
  try {
    actual = await got();
  } catch (e) {
    actual = problem(e);
  }
  if (actual === expected) run.passed += 1;
  else run.failed += 1;
  line(run, id, `${name}: ${actual === expected ? 'pass' : `fail: expected ${expected} got ${actual}`}`);
}
function skip(run: Run, id: string, name: string, why: string) {
  run.skipped += 1;
  line(run, id, `${name}: skip: ${why}`);
}
async function rejects(call: () => Promise<unknown>): Promise<string> {
  try {
    await call();
    return 'no error';
  } catch (e) {
    return problem(e);
  }
}

async function granted(): Promise<Set<string>> {
  const status = await healthStatus({ read: K.READ, write: K.WRITE });
  return new Set(status.writes.filter((w) => w.write === 'granted').map((w) => w.type));
}

/** Runs the check if the app may write every type it depends on, else skips it. */
async function needs(
  run: Run,
  can: Set<string>,
  types: string[],
  id: string,
  name: string,
  expected: string,
  got: () => Promise<string>,
) {
  const denied = types.filter((t) => !can.has(t));
  if (denied.length > 0) skip(run, id, name, `write denied for ${denied.join(', ')}, nothing to compare`);
  else await check(run, id, name, expected, got);
}

async function allSamples(type: HealthSamplesOptions['type'], range: { start: number; end: number }, unit?: string) {
  const found: HealthSample[] = [];
  let after: string | undefined;
  do {
    const page = await healthSamples({ type, ...range, unit, limit: 1000, after });
    found.push(...page.samples);
    after = page.next ?? undefined;
  } while (after !== undefined);
  return found;
}
const sources = (samples: HealthSample[]) =>
  [...new Set(samples.map((s) => `${s.source} ${s.apple?.sourceBundleId}`))].join(', ') || 'no data';
const ours = (samples: HealthSample[]) => samples.filter((s) => s.syncId?.startsWith(K.SYNC));
const day = (type: HealthSamplesOptions['type'], date: string, unit?: string) =>
  healthSamples({ type, date, zone: K.ZONE, unit }).then((p) => ours(p.samples));

async function ourIds(type: DeleteHealthSamplesOptions['type']): Promise<string[]> {
  if (type === 'workouts') {
    const ids: string[] = [];
    let after: string | undefined;
    do {
      const page = await healthWorkouts({ ...K.WINDOW, limit: 500, after });
      ids.push(...page.workouts.filter((w) => w.syncId?.startsWith(K.SYNC)).map((w) => w.id));
      after = page.next ?? undefined;
    } while (after !== undefined);
    return ids;
  }
  return ours(await allSamples(type as HealthSamplesOptions['type'], K.WINDOW)).map((s) => s.id);
}

/** Deletes what this app wrote of one type and says how many. */
async function remove(type: DeleteHealthSamplesOptions['type']): Promise<number> {
  const ids = await ourIds(type);
  let count = 0;
  for (let at = 0; at < ids.length; at += 200) {
    count += (await deleteHealthSamples({ type, ids: ids.slice(at, at + 200) })).count;
  }
  return count;
}

async function ask(run: Run) {
  try {
    const status = await requestHealthAuthorization({ read: K.READ, write: K.WRITE });
    await check(run, 'available', 'Health is available', 'true', async () => String(status.available));
    await check(run, 'state', 'state after asking', 'unknown', async () => status.state);
    await check(run, 'reads', 'no read is called granted or denied', 'unknown', async () =>
      [...new Set(status.types.map((t) => t.read))].join(', '),
    );
    for (const w of status.writes) {
      if (w.write === 'denied') skip(run, `write-${w.type}`, `write access ${w.type}`, 'denied by the person');
      else await check(run, `write-${w.type}`, `write access ${w.type}`, 'granted', async () => w.write);
    }
  } catch (e) {
    await check(run, 'request', 'permission request', 'finished', async () => problem(e));
  }
}

/** One save: all ids when allowed, the typed error "denied" when not. */
async function save(run: Run, can: Set<string>, types: string[], id: string, count: number, call: () => Promise<number>) {
  const name = `write ${id}`;
  if (types.every((t) => can.has(t))) {
    await check(run, id, name, `${count} saved`, async () => `${await call()} saved`);
    return;
  }
  const answer = await rejects(call);
  if (answer === 'NotAllowedError denied') skip(run, id, name, `write denied (save answered ${answer})`);
  else await check(run, id, name, 'NotAllowedError denied', async () => answer);
}

async function saveAll(samples: readonly (typeof K.PAGING)[number][]): Promise<number> {
  let saved = 0;
  for (let at = 0; at < samples.length; at += 200) {
    saved += (await saveHealthSamples({ samples: samples.slice(at, at + 200) })).ids.length;
  }
  return saved;
}

async function write(run: Run) {
  const can = await granted();
  // Start from nothing, so a second run gives the same answers.
  for (const type of DELETE_ORDER) {
    if (can.has(type)) await check(run, `empty-${type}`, `remove earlier ${type}`, 'done', async () => (await remove(type), 'done'));
  }
  for (const group of K.KNOWN) {
    await save(run, can, [group.type], group.type, group.samples.length, () => saveAll(group.samples));
  }
  await save(run, can, ['workouts', 'activeEnergy', 'distance'], 'workout', 1, async () => {
    const saved = await saveHealthWorkout(K.WORKOUT);
    return saved.id == null ? 0 : 1;
  });
  await save(run, can, ['heartRate'], 'paging', K.PAGING.length, () => saveAll(K.PAGING));
  for (const retry of K.RETRY) {
    await needs(run, can, ['water'], `retry-${retry.id}`, retry.name, retry.expect, async () => {
      await saveHealthSamples({ samples: [retry.save] });
      return list(ours(await allSamples('water', K.WATER_RANGE, 'mL')).map((s) => s.value));
    });
  }
}

async function total(
  type: NonNullable<HealthStatisticsOptions['type']>,
  date: string,
  unit?: string,
): Promise<string> {
  return num((await healthStatistics({ type, date, zone: K.ZONE, unit })).buckets[0].value);
}

async function drain(after?: string) {
  const added: HealthSample[] = [];
  const deleted: string[] = [];
  let cursor = after;
  for (;;) {
    const changes = await healthChanges(
      cursor === undefined ? { type: 'peakFlow', start: K.WINDOW.start } : { type: 'peakFlow', after: cursor },
    );
    added.push(...changes.samples);
    deleted.push(...changes.deleted);
    cursor = changes.next;
    if (!changes.more) return { added: ours(added), deleted, next: changes.next };
  }
}
const syncIds = (samples: HealthSample[]) => samples.map((s) => s.syncId).join(', ') || 'none';

async function changes(run: Run, can: Set<string>) {
  if (!can.has('peakFlow')) {
    skip(run, 'changes', 'anchored changes', 'write denied for peakFlow');
    return;
  }
  try {
    await remove('peakFlow');
    await saveHealthSamples({ samples: [K.CHANGE_A] });
    const first = await drain();
    await check(run, 'changes-first', 'changes: first call', 'eahx.flow.a', async () => syncIds(first.added));
    const added = (await saveHealthSamples({ samples: [K.CHANGE_B] })).ids;
    const second = await drain(first.next);
    await check(run, 'changes-add', 'changes: after an add', 'eahx.flow.b', async () => syncIds(second.added));
    await deleteHealthSamples({ type: 'peakFlow', ids: added });
    const third = await drain(second.next);
    await check(run, 'changes-delete', 'changes: after a delete', 'deleted id reported', async () =>
      added.length === 1 && third.deleted.includes(added[0]) ? 'deleted id reported' : 'deleted id missing',
    );
    await check(run, 'changes-damaged', 'changes: damaged cursor', 'InvalidStateError cursor-stale', () =>
      rejects(() => healthChanges({ type: 'peakFlow', after: 'not-a-cursor' })),
    );
    await check(run, 'changes-other', 'changes: cursor of another type', 'InvalidStateError cursor-stale', () =>
      rejects(() => healthChanges({ type: 'water', after: third.next })),
    );
  } catch (e) {
    await check(run, 'changes', 'anchored changes', 'finished', async () => problem(e));
  }
}

async function badUnits(run: Run) {
  const date = '2019-04-10';
  const zone = K.ZONE;
  const at = K.CHANGE_A.start;
  const cases: [string, string, () => Promise<unknown>][] = [
    ['unknown', 'unknown unit word', () => healthStatistics({ type: 'steps', date, zone, unit: 'furlong' })],
    ['family', 'kg for steps', () => healthStatistics({ type: 'steps', date, zone, unit: 'kg' })],
    ['percent', '% for body fat', () => healthStatistics({ type: 'bodyFat', date, zone, unit: '%' })],
    ['calorie', 'calorie for energy', () => healthStatistics({ type: 'activeEnergy', date, zone, unit: 'calorie' })],
    ['glucose', 'mmol/L for weight', () => healthStatistics({ type: 'weight', date, zone, unit: 'mmol/L' })],
    ['samples', 'degC for heart rate samples', () => healthSamples({ type: 'heartRate', date, zone, unit: 'degC' })],
    ['unitless', 'a unit for sleep', () => healthSamples({ type: 'sleep', date, zone, unit: 'min' })],
    ['changes', 'm for weight changes', () => healthChanges({ type: 'weight', unit: 'm' })],
    ['save-none', 'save a value without a unit', () => saveHealthSamples({ samples: [{ type: 'weight', start: at, value: 70 }] })],
    ['save-unknown', 'save with an unknown unit', () => saveHealthSamples({ samples: [{ type: 'weight', start: at, value: 70, unit: 'stones' }] })],
    ['save-family', 'save steps in degC', () => saveHealthSamples({ samples: [{ type: 'steps', start: at, value: 1, unit: 'degC' }] })],
  ];
  for (const [id, name, call] of cases) {
    await check(run, `unit-${id}`, `bad unit: ${name}`, K.BAD_UNIT, () => rejects(call));
  }
}

async function read(run: Run) {
  const can = await granted();
  const S = K.EXPECT_STEPS;
  const zone = K.ZONE;

  // A read is never "denied": without access it is empty.
  for (const type of K.WRITE) {
    if (type === 'workouts') continue;
    await check(run, `quiet-${type}`, `read ${type} is not an error`, 'no error', () =>
      rejects(() => healthSamples({ type, date: '2019-04-10', zone })),
    );
  }
  if (!K.WRITE.some((t) => can.has(t))) {
    await check(run, 'empty', 'nothing is visible without access', '0 samples', async () => {
      let count = 0;
      for (const type of K.WRITE) {
        if (type !== 'workouts') count += (await allSamples(type as HealthSamplesOptions['type'], K.WINDOW)).length;
      }
      return `${count} samples`;
    });
  }

  await needs(run, can, ['steps'], 'steps', 'steps total', S.april10, () => total('steps', '2019-04-10'));
  await needs(run, can, ['steps'], 'zero', 'a zero is 0', S.zeroDay.value, () => total('steps', S.zeroDay.date));
  await needs(run, can, ['steps'], 'nodata', 'an empty day is no data', S.emptyDay.value, () => total('steps', S.emptyDay.date));
  for (const [id, dst] of [['spring', S.spring], ['autumn', S.autumn]] as const) {
    await needs(run, can, ['steps'], id, `${dst.hours} hour day`, `${dst.lengthMs} ms, ${dst.hours} hours, ${dst.value}`, async () => {
      const whole = (await healthStatistics({ type: 'steps', date: dst.date, zone })).buckets[0];
      const hours = (await healthStatistics({ type: 'steps', date: dst.date, zone, interval: 'PT1H' })).buckets;
      return `${whole.end - whole.start} ms, ${hours.length} hours, ${num(whole.value)}`;
    });
  }
  await needs(run, can, ['steps'], 'hourly', 'hourly buckets from 31 January', S.hourly.values, async () => {
    const { start, end } = S.hourly;
    const r = await healthStatistics({ type: 'steps', start, end, zone, interval: 'PT1H' });
    return r.buckets.map((b) => num(b.value)).join(', ');
  });
  await needs(run, can, ['steps'], 'monthly', 'monthly buckets from 31 January',
    `${S.monthly.starts}; end ${S.monthly.lastEnd}; ${S.monthly.values}`, async () => {
      const { start, end } = S.monthly;
      const b = (await healthStatistics({ type: 'steps', start, end, zone, interval: 'P1M' })).buckets;
      const last = b.length > 0 ? utc(b[b.length - 1].end) : 'none';
      return `${b.map((x) => utc(x.start)).join(', ')}; end ${last}; ${b.map((x) => num(x.value)).join(', ')}`;
    });

  const night = () => healthSleep({ date: K.EXPECT_SLEEP.date, zone, sourceBundleId: K.APP_ID });
  const E = K.EXPECT_SLEEP;
  await needs(run, can, ['sleep'], 'sleep', 'sleep session', `${E.sessions}, ${E.date}, ${E.span}`, async () => {
    const sessions = (await night()).sessions;
    const s = sessions[0];
    return s ? `${sessions.length}, ${s.date}, ${utc(s.start)} to ${utc(s.end)}` : 'no data';
  });
  await needs(run, can, ['sleep'], 'sleep-minutes', 'sleep minutes', E.minutes, async () => {
    const s = (await night()).sessions[0];
    if (!s) return 'no data';
    return `asleep ${num(s.asleepMinutes)}, core ${num(s.coreMinutes)}, deep ${num(s.deepMinutes)}, rem ${num(s.remMinutes)}, ` +
      `unspecified ${num(s.unspecifiedMinutes)}, awake ${num(s.awakeMinutes)}, inBed ${num(s.inBedMinutes)}`;
  });
  await needs(run, can, ['sleep'], 'sleep-stages', 'sleep stages', E.stages, async () =>
    (await night()).sessions[0]?.stages.map((s) => s.stage).join(', ') ?? 'no data',
  );

  const rawSleep = async () => ours((await healthSamples({ type: 'sleep', ...K.EXPECT_RAW_SLEEP.range, zone })).samples);
  await needs(run, can, ['sleep'], 'sleep-raw', 'raw sleep: stage, start and end', K.EXPECT_RAW_SLEEP.samples, async () =>
    (await rawSleep()).map((s) => `${s.category} ${utc(s.start)} to ${utc(s.end)}`).join(', ') || 'no data',
  );
  await needs(run, can, ['sleep'], 'sleep-source', 'raw sleep: source', K.EXPECT_SOURCE, async () => sources(await rawSleep()));

  await needs(run, can, ['heartRate'], 'heart-raw', 'raw heart rate: value and time', K.EXPECT_HEART.raw, async () =>
    (await day('heartRate', '2019-04-10')).map((s) => `${num(s.value)} at ${utc(s.start)}`).join(', ') || 'no data',
  );
  await needs(run, can, ['heartRate'], 'heart-source', 'raw heart rate: source', K.EXPECT_SOURCE, async () =>
    sources(await day('heartRate', '2019-04-10')),
  );
  await needs(run, can, ['heartRate'], 'heart', 'heart rate samples', K.EXPECT_HEART.samples, async () =>
    list((await day('heartRate', '2019-04-10')).map((s) => s.value)),
  );
  await needs(run, can, ['heartRate'], 'heart-stats', 'heart rate min, max, latest', K.EXPECT_HEART.minMaxLatest, async () => {
    const b = (await healthStatistics({ type: 'heartRate', date: '2019-04-10', zone })).buckets[0];
    return `${num(b.min)}, ${num(b.max)}, ${num(b.latest)}`;
  });
  await needs(run, can, ['activeEnergy'], 'energy', 'active energy', K.EXPECT_ENERGY.april10, () => total('activeEnergy', '2019-04-10'));
  for (const date of ['2019-04-20', '2019-04-21']) {
    await needs(run, can, ['activeEnergy'], `midnight-${date}`, `sample across midnight on ${date}`, K.EXPECT_ENERGY.midnight, async () => {
      const found = (await day('activeEnergy', date)).find((s) => s.syncId === 'eahx.energy.midnight');
      return found ? `${utc(found.start)} to ${utc(found.end)}` : 'no data';
    });
  }
  await needs(run, can, ['protein'], 'protein', 'protein g', K.EXPECT_PROTEIN, () => total('protein', '2019-04-10'));
  await needs(run, can, ['caffeine'], 'caffeine-mg', 'caffeine mg', K.EXPECT_CAFFEINE.mg, () => total('caffeine', '2019-04-10', 'mg'));
  await needs(run, can, ['caffeine'], 'caffeine-g', 'caffeine g', K.EXPECT_CAFFEINE.g, () => total('caffeine', '2019-04-10', 'g'));
  await needs(run, can, ['mindfulMinutes'], 'mindful', 'overlapping mindful minutes', K.EXPECT_MINDFUL.union, () =>
    total('mindfulMinutes', '2019-04-10'),
  );
  await needs(run, can, ['mindfulMinutes'], 'mindful-samples', 'mindful samples', K.EXPECT_MINDFUL.samples, async () =>
    list((await day('mindfulMinutes', '2019-04-10')).map((s) => s.value)),
  );
  await needs(run, can, ['weight'], 'weight', 'weight kg', K.EXPECT_WEIGHT, () => total('weight', '2019-04-10'));
  await needs(run, can, ['bmi'], 'bmi', 'BMI', K.EXPECT_BMI, () => total('bmi', '2019-04-10'));
  await needs(run, can, ['bodyFat'], 'bodyfat', 'body fat percent', K.EXPECT_BODY_FAT.percent, () => total('bodyFat', '2019-04-10'));
  await needs(run, can, ['bodyFat'], 'bodyfat-fraction', 'body fat fraction', K.EXPECT_BODY_FAT.fraction, () =>
    total('bodyFat', '2019-04-10', 'fraction'),
  );
  for (const unit of ['degC', 'degF'] as const) {
    await needs(run, can, ['bodyTemperature'], `temp-${unit}`, `body temperature ${unit}`, K.EXPECT_TEMPERATURE[unit], async () =>
      list((await day('bodyTemperature', '2019-04-10', unit)).map((s) => s.value)),
    );
  }
  await needs(run, can, ['workouts', 'activeEnergy', 'distance'], 'workout', 'workout', K.EXPECT_WORKOUT.text, async () => {
    const page = await healthWorkouts({ date: K.EXPECT_WORKOUT.date, zone });
    const w = page.workouts.find((x) => x.syncId === K.WORKOUT.syncId);
    return w ? `${w.activity}, ${num(w.duration)} s, ${num(w.energy)} kcal, ${num(w.distance)} m` : 'no data';
  });

  for (const type of ['standTime', 'exerciseTime'] as const) {
    await check(run, type, `${type} (apps cannot write it, so no data is expected)`, 'no data', () => total(type, '2019-04-10'));
  }

  if (!can.has('heartRate')) skip(run, 'paging', 'paging', 'write denied for heartRate');
  else {
    let pages = 0;
    let biggest = 0;
    let rows = 0;
    const ids = new Set<string>();
    const synced = new Set<string>();
    await check(run, 'paging', 'paging by 500, each id once', K.EXPECT_PAGING, async () => {
      let after: string | undefined;
      do {
        const page = await healthSamples({ type: 'heartRate', ...K.PAGING_RANGE, limit: 500, after });
        pages += 1;
        biggest = Math.max(biggest, page.samples.length);
        for (const s of ours(page.samples)) {
          rows += 1;
          ids.add(s.id);
          synced.add(s.syncId ?? '');
        }
        after = page.next ?? undefined;
      } while (after !== undefined && pages < 100);
      return `${rows} samples, ${ids.size} ids, ${synced.size} syncIds`;
    });
    await check(run, 'paging-size', 'no page over 500, at least 5 pages', 'true', async () => String(biggest <= 500 && pages >= 5));
  }

  await changes(run, can);
  await badUnits(run);
}

async function cleanup(run: Run) {
  const can = await granted();
  for (const type of DELETE_ORDER) {
    if (!can.has(type)) {
      skip(run, type, `delete ${type}`, 'write denied');
      continue;
    }
    await check(run, type, `delete ${type}`, '0 left', async () => {
      await remove(type);
      return `${(await ourIds(type)).length} left`;
    });
  }
  await needs(run, can, ['protein'], 'gone', 'a deleted day reads as no data', 'no data', () => total('protein', '2019-04-10'));
}

const steps: Record<Step, (run: Run) => Promise<void>> = { ask, write, read, cleanup };

export async function runStep(name: string) {
  const step = name as Step;
  const run: Run = { step, lines: [], passed: 0, failed: 0, skipped: 0 };
  try {
    await steps[step](run);
  } catch (e) {
    await check(run, 'step', `step ${step}`, 'finished', async () => problem(e));
  }
  results[step] = run;

  const summary = (s: Step) => {
    const r = results[s];
    return r ? `${s}: ${r.passed} passed, ${r.failed} failed, ${r.skipped} skipped` : `${s}: not run`;
  };
  const runs = Object.values(results) as Run[];
  const sum = (key: 'passed' | 'failed' | 'skipped') => runs.reduce((n, r) => n + r[key], 0);
  return {
    ask: summary('ask'),
    write: summary('write'),
    read: summary('read'),
    cleanup: summary('cleanup'),
    total: `checks: ${sum('passed')} passed, ${sum('failed')} failed, ${sum('skipped')} skipped`,
    lines: [...run.lines],
  };
}
