import {
  deleteHealthSamples,
  healthActivityRings,
  healthChanges,
  healthProfile,
  healthRoute,
  healthSamples,
  healthSeries,
  healthSleep,
  healthStatistics,
  healthStatus,
  healthWorkouts,
  saveHealthSamples,
  saveHealthWorkout,
} from "local/health";
import type { HealthSample } from "local/health";
import { check, newReport, num, skip, told, writable } from "./report";
import type { Report } from "./report";
import { at, EXTRA, GROUPS, READ, sample, SYNC, WINDOW, WORKOUT, WORKOUT_NEEDS, WRITE, ZONE } from "./samples";

const DAY = "2019-04-10";
const MISSING = "00000000-0000-4000-8000-000000000000";
const RANGE = { start: null, end: null, date: null, zone: ZONE };
const day = (date: string) => ({ ...RANGE, date });

const samples = (type: string, more: Partial<Parameters<typeof healthSamples>[0]>) =>
  healthSamples({
    type, ...RANGE, order: null, limit: null, after: null, unit: null, includeManual: null, metadata: null, ...more,
  });
const statistics = (type: string, more: Partial<Parameters<typeof healthStatistics>[0]>) =>
  healthStatistics({ type, ...RANGE, interval: null, unit: null, includeManual: null, ...more });
const workouts = (more: Partial<Parameters<typeof healthWorkouts>[0]>) =>
  healthWorkouts({ ...RANGE, order: null, limit: null, after: null, includeManual: null, metadata: null, ...more });
const changes = (type: string, more: Partial<Parameters<typeof healthChanges>[0]>) =>
  healthChanges({ type, after: null, start: null, limit: null, unit: null, metadata: null, ...more });

const ours = (rows: HealthSample[]) => rows.filter(row => row.syncId?.startsWith(SYNC));

/** Only means something on a fresh install, before the sheet was ever shown. */
export async function checkBefore(): Promise<Report> {
  const report = newReport();
  const status = await healthStatus({ read: READ, write: WRITE });
  if (status.state !== "prompt") {
    // "unknown" also means that HealthKit could not say. A read tells the two apart.
    const answer = await statistics("steps", day(DAY));
    skip(report, "before", "before asking", `state is ${status.state}, a read answers ${told(answer, () => "ok")}`);
    return report;
  }
  await check(report, "before-status", "status before asking", "ok true prompt", async () =>
    `${status.status} ${status.available} ${status.state}`);
  await check(report, "before-read", "a read before asking", "requestHealthAuthorization, 0 buckets", async () => {
    const answer = await statistics("steps", day(DAY));
    return `${answer.status}, ${answer.buckets.length} buckets`;
  });
  await check(report, "before-profile", "the profile before asking", "requestHealthAuthorization", async () =>
    (await healthProfile()).status);
  await check(report, "before-write", "a write before asking", "requestHealthAuthorization, 0 ids", async () => {
    const answer = await saveHealthSamples({ samples: EXTRA });
    return `${answer.status}, ${answer.ids.length} ids`;
  });
  return report;
}

export async function checkPermission(): Promise<Report> {
  const report = newReport();
  const status = await healthStatus({ read: READ, write: WRITE });
  await check(report, "ask-status", "status after asking", "ok true", async () => `${status.status} ${status.available}`);
  await check(report, "ask-reads", "a read is never called granted or denied", `${READ.length} unknown`, async () => {
    const words = [...new Set(status.types.map(row => row.read))];
    return `${status.types.length} ${words.join(", ")}`;
  });
  for (const row of status.writes) {
    const name = `write access ${row.type}`;
    if (row.write === "granted") await check(report, `ask-${row.type}`, name, "granted", async () => row.write);
    else skip(report, `ask-${row.type}`, name, row.write);
  }
  return report;
}

async function idsOf(type: string): Promise<string[]> {
  if (type === "workouts") {
    const page = await workouts({ ...WINDOW, limit: 500 });
    return page.workouts.filter(row => row.syncId?.startsWith(SYNC)).map(row => row.id);
  }
  return ours((await samples(type, { ...WINDOW, limit: 1000 })).samples).map(row => row.id);
}

/** Workouts go first: deleting one also deletes the energy and distance saved with it. */
const KINDS = ["workouts", ...GROUPS.map(group => group.type), "water"];

async function remove(type: string): Promise<string> {
  const ids = await idsOf(type);
  if (ids.length === 0) return "0 left";
  const answer = await deleteHealthSamples({ type, ids });
  if (answer.status !== "ok" || answer.count !== ids.length) {
    return `${answer.status}, ${answer.count} of ${ids.length} deleted`;
  }
  return `${(await idsOf(type)).length} left`;
}

export async function writeSamples(): Promise<Report> {
  const report = newReport();
  const can = await writable();
  const allowed = (needs: string[]) => needs.every(type => can.has(type));

  for (const group of GROUPS) {
    const name = `save ${group.id}`;
    const save = async () => {
      const answer = await saveHealthSamples({ samples: group.samples });
      return `${answer.status}, ${answer.ids.length} ids`;
    };
    if (allowed(group.needs)) {
      if ((await idsOf(group.type)).length > 0) await remove(group.type);
      await check(report, `write-${group.id}`, name, `ok, ${group.samples.length} ids`, save);
    } else {
      await check(report, `write-${group.id}`, `${name} without access`, "denied, 0 ids", save);
    }
  }

  const saveWorkout = async () => {
    const answer = await saveHealthWorkout(WORKOUT);
    return `${answer.status}, ${answer.id === null ? "no id" : "id"}`;
  };
  if (allowed(WORKOUT_NEEDS)) {
    if ((await idsOf("workouts")).length > 0) await remove("workouts");
    await check(report, "write-workout", "save a workout", "ok, id", saveWorkout);
  } else {
    await check(report, "write-workout", "save a workout without access", "denied, no id", saveWorkout);
  }

  await check(report, "write-no-unit", "save a value without a unit", "invalid, 0 ids", async () => {
    const answer = await saveHealthSamples({ samples: [sample("bad", "weight", at(8), { value: 70 })] });
    return `${answer.status}, ${answer.ids.length} ids`;
  });
  return report;
}

async function readEverything(report: Report, can: Set<string>): Promise<void> {
  const needs = async (types: string[], id: string, name: string, expected: string, got: () => Promise<string>) => {
    const missing = types.filter(type => !can.has(type));
    if (missing.length === 0) await check(report, id, name, expected, got);
    else skip(report, id, name, `no write access for ${missing.join(", ")}`);
  };
  const first = async (type: string, unit: string | null = null) => {
    const page = await samples(type, { ...day(DAY), unit, metadata: true });
    return { page, row: ours(page.samples)[0] };
  };

  await needs(["steps"], "steps", "steps of a day", "2000 count", async () => {
    const answer = await statistics("steps", day(DAY));
    return told(answer, () => `${num(answer.buckets[0].value)} ${answer.unit}`);
  });
  await needs(["steps"], "zero", "a recorded zero", "0", async () => {
    const answer = await statistics("steps", day("2019-04-12"));
    return told(answer, () => num(answer.buckets[0].value));
  });
  await check(report, "empty", "a day with nothing", "1 bucket, no data", async () => {
    const answer = await statistics("steps", day("2019-04-13"));
    return told(answer, () => `${answer.buckets.length} bucket, ${num(answer.buckets[0].value)}`);
  });
  await needs(["steps"], "hourly", "steps by the hour", "24 buckets, 12:00 1200, 15:00 800", async () => {
    const answer = await statistics("steps", { ...day(DAY), interval: "PT1H" });
    const full = answer.buckets.filter(row => row.value !== null);
    return told(answer, () =>
      [`${answer.buckets.length} buckets`, ...full.map(row => `${(row.start - at(0)) / 3_600_000}:00 ${num(row.value)}`)]
        .join(", "));
  });
  await needs(["weight"], "weight", "weight in lb, typed in by hand", "155.426 lb, manual true", async () => {
    const { page, row } = await first("weight", "lb");
    return told(page, () => (row ? `${num(row.value)} ${page.unit}, manual ${row.manual}` : "no data"));
  });
  await needs(["bloodPressure"], "pressure", "blood pressure", "120/80 mmHg, no value", async () => {
    const { page, row } = await first("bloodPressure");
    const part = (type: string) => row?.parts.find(found => found.type === type);
    return told(page, () =>
      row
        ? `${num(part("bloodPressureSystolic")?.value ?? null)}/${num(part("bloodPressureDiastolic")?.value ?? null)} ` +
          `${row.parts[0]?.unit}, ${row.value === null ? "no value" : "a value"}`
        : "no data");
  });
  await needs(["protein", "dietaryEnergy"], "food", "food", "Lentil soup, dietaryEnergy 350 kcal, protein 18 g, meal lunch", async () => {
    const { page, row } = await first("food");
    const parts = (row?.parts ?? []).map(part => `${part.type} ${num(part.value)} ${part.unit}`).sort();
    const meal = row?.metadata.find(entry => entry.key === "meal")?.value;
    return told(page, () => (row ? [row.name, ...parts, `meal ${meal}`].join(", ") : "no data"));
  });
  await needs(["mindfulMinutes"], "mindful", "mindful minutes", "10 min", async () => {
    const answer = await statistics("mindfulMinutes", day(DAY));
    return told(answer, () => `${num(answer.buckets[0].value)} ${answer.unit}`);
  });
  await needs(["heartRate"], "times", "a sample keeps its times, zone and source", "60, true, Europe/Paris, true", async () => {
    const { page, row } = await first("heartRate");
    return told(page, () =>
      row ? `${num(row.value)}, ${row.start === at(8) && row.end === at(8)}, ${row.zone}, ${row.source !== null}` : "no data");
  });

  await needs(["heartRate"], "pages", "pages of 2, then a null cursor", "2 2 1, 60 61 62 63 64, next null", async () => {
    const sizes: number[] = [];
    const values: string[] = [];
    let after: string | null = null;
    for (;;) {
      const page: Awaited<ReturnType<typeof samples>> = await samples("heartRate", { ...day(DAY), limit: 2, after });
      if (page.status !== "ok") return page.status;
      sizes.push(page.samples.length);
      values.push(...page.samples.map(row => num(row.value)));
      after = page.next;
      if (after === null || sizes.length > 9) break;
    }
    return `${sizes.join(" ")}, ${values.join(" ")}, next ${after}`;
  });

  await needs(["sleep"], "sleep", "a night", `${DAY}, asleep 225, core 120, deep 60, rem 45, awake 15, in bed no data`, async () => {
    const answer = await healthSleep({ ...day(DAY), gapMinutes: null, sourceBundleId: null });
    const night = answer.sessions[0];
    return told(answer, () =>
      night
        ? `${night.date}, asleep ${num(night.asleepMinutes)}, core ${num(night.coreMinutes)}, deep ${num(night.deepMinutes)}, ` +
          `rem ${num(night.remMinutes)}, awake ${num(night.awakeMinutes)}, in bed ${num(night.inBedMinutes)}`
        : "no data");
  });

  let workout = MISSING;
  await needs(WORKOUT_NEEDS, "workout", "a workout", "running, 1800 s, 300 kcal, 5000 m, indoor false, shoe blue", async () => {
    const page = await workouts({ ...day("2019-04-11"), metadata: true });
    const row = page.workouts.find(found => found.syncId === WORKOUT.syncId);
    if (row) workout = row.id;
    return told(page, () =>
      row
        ? `${row.activity}, ${num(row.duration)} ${page.durationUnit}, ${num(row.energy)} ${page.energyUnit}, ` +
          `${num(row.distance)} ${page.distanceUnit}, indoor ${row.indoor}, ` +
          `shoe ${row.metadata.find(entry => entry.key === "shoe")?.value}`
        : "no data");
  });
  await needs(WORKOUT_NEEDS, "route", "a workout saved without a route", "ok, 0 points, next null", async () => {
    const answer = await healthRoute({ id: workout, limit: null, after: null });
    return `${answer.status}, ${answer.points.length} points, next ${answer.next}`;
  });

  // Nobody can write an ECG, a heartbeat series or rings, so only the shape of the answer is known.
  for (const type of ["electrocardiogram", "heartbeat"]) {
    await check(report, `series-${type}`, `${type} with an unknown id`, "not-found, 0 points", async () => {
      const answer = await healthSeries({ type, id: MISSING, limit: null, after: null });
      return `${answer.status}, ${answer.points.length} points`;
    });
  }
  await check(report, "rings", "activity rings in 2019", "ok, 0 days", async () => {
    const answer = await healthActivityRings({ fromDate: "2019-04-01", toDate: "2019-04-30" });
    return `${answer.status}, ${answer.days.length} days`;
  });
  await check(report, "profile", "the profile", "ok, text or null", async () => {
    const answer = await healthProfile();
    const facts = [answer.birthDate, answer.sex, answer.bloodType];
    const fine = facts.every(fact => fact === null || typeof fact === "string");
    return `${answer.status}, ${fine ? "text or null" : "something else"}`;
  });
}

async function readMistakes(report: Report): Promise<void> {
  const cases: [string, string, string, () => Promise<{ status: string; message: string | null }>][] = [
    ["unit", "a unit that does not fit", "invalid", () => statistics("steps", { ...day(DAY), unit: "kg" })],
    ["type", "an unknown type", "invalid", () => samples("stepz", day(DAY))],
    ["date", "a date that does not exist", "invalid", () => statistics("steps", day("2019-02-30"))],
    ["range", "a date and a start", "invalid", () => statistics("steps", { ...day(DAY), start: at(0) })],
    ["zone", "an unknown zone", "invalid", () => statistics("steps", { ...day(DAY), zone: "Mars/Base" })],
    ["large", "more than 400 buckets", "too-large", () => statistics("steps", { ...WINDOW, interval: "PT1H" })],
    ["cursor", "a damaged cursor", "cursor-stale", () => samples("steps", { ...day(DAY), after: "nonsense" })],
    ["route", "the route of an unknown workout", "not-found", () => healthRoute({ id: MISSING, limit: null, after: null })],
  ];
  for (const [id, name, expected, call] of cases) {
    await check(report, `bad-${id}`, name, expected, async () => (await call()).status);
  }
  await check(report, "bad-shape", "a bad unit has a message and no data", "message, 0 buckets", async () => {
    const answer = await statistics("steps", { ...day(DAY), unit: "kg" });
    return `${answer.message ? "message" : "no message"}, ${answer.buckets.length} buckets`;
  });
}

export async function readSamples(): Promise<Report> {
  const report = newReport();
  const can = await writable();
  await readEverything(report, can);
  await readMistakes(report);

  // Makes water a type this app has read, so the change stream speaks about it.
  await check(report, "water", "water before the change", "ok, 0 samples", async () => {
    const page = await samples("water", day(DAY));
    return `${page.status}, ${ours(page.samples).length} samples`;
  });

  // Paged, so `more` and a cursor from an earlier answer are both used.
  await check(report, "changes", "changes since the start of 2019", can.has("heartRate") ? "ok, 5 samples" : "ok, 0 samples", async () => {
    let count = 0;
    let answer = await changes("heartRate", { start: WINDOW.start, limit: 2 });
    for (let page = 0; answer.status === "ok" && page < 50; page += 1) {
      count += ours(answer.samples).length;
      if (!answer.more) break;
      answer = await changes("heartRate", { after: answer.next, limit: 2 });
    }
    report.cursor = answer.next ?? "";
    return `${answer.status}, ${count} samples`;
  });
  return report;
}

export async function saveOne(type: string): Promise<Report> {
  const report = newReport();
  const samples = EXTRA.filter(row => row.type === type);
  if ((await writable()).has(type)) {
    await check(report, "change", `save ${type}`, "ok, 1 ids", async () => {
      const answer = await saveHealthSamples({ samples });
      return `${answer.status}, ${answer.ids.length} ids`;
    });
  } else skip(report, "change", `save ${type}`, "no write access");
  return report;
}

export async function removeSamples(cursor: string): Promise<Report> {
  const report = newReport();
  const can = await writable();
  const doomed = can.has("heartRate") ? await idsOf("heartRate") : [];
  for (const type of KINDS) {
    if (type === "workouts" ? !can.has(type) : type !== "food" && !can.has(type)) {
      skip(report, `remove-${type}`, `delete ${type}`, "no write access");
    } else await check(report, `remove-${type}`, `delete ${type}`, "0 left", () => remove(type));
  }
  if (cursor === "" || doomed.length === 0) skip(report, "deleted", "deletions since the cursor", "nothing saved, or Read was not pressed");
  else {
    await check(report, "deleted", "deletions since the cursor", `ok, ${doomed.length} of ${doomed.length}`, async () => {
      const answer = await changes("heartRate", { after: cursor });
      const seen = doomed.filter(id => answer.deleted.includes(id)).length;
      return `${answer.status}, ${seen} of ${doomed.length}`;
    });
  }
  return report;
}
