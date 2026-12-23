// Fixed synthetic samples, all in 2019. The expected values next to them are
// worked out by hand, not by the module under test.
import type { HealthSampleInit } from "local/health";

export const ZONE = "Europe/Paris";
/** Every sample this app writes has a syncId that starts with this. */
export const SYNC = "eahx3.";

// 10 April 2019 in Paris is UTC+2.
export const at = (hour: number, minute = 0, day = 10) => Date.UTC(2019, 3, day, hour - 2, minute);
export const WINDOW = { start: Date.UTC(2019, 0, 1), end: Date.UTC(2019, 11, 31) };

/** Every key is required on Exact 3, so the unused ones are null. */
export function sample(id: string, type: string, start: number, more: Partial<HealthSampleInit>): HealthSampleInit {
  return {
    type,
    start,
    end: null,
    value: null,
    unit: null,
    category: null,
    name: null,
    parts: null,
    zone: ZONE,
    manual: null,
    syncId: SYNC + id,
    syncVersion: 1,
    metadata: null,
    ...more,
  };
}

const heart = (id: string, minute: number, value: number) =>
  sample(`heart.${id}`, "heartRate", at(8, minute), { value, unit: "count/min" });

/** Each group is saved with one call. `needs` lists the write types it depends on. */
export const GROUPS: { id: string; type: string; needs: string[]; samples: HealthSampleInit[] }[] = [
  {
    id: "steps",
    type: "steps",
    needs: ["steps"],
    samples: [
      sample("steps.a", "steps", at(12), { end: at(12, 5), value: 1200, unit: "count" }),
      sample("steps.b", "steps", at(15), { end: at(15, 5), value: 800, unit: "count" }),
      sample("steps.zero", "steps", at(12, 0, 12), { end: at(12, 5, 12), value: 0, unit: "count" }),
    ],
  },
  {
    id: "heart",
    type: "heartRate",
    needs: ["heartRate"],
    samples: [heart("a", 0, 60), heart("b", 1, 61), heart("c", 2, 62), heart("d", 3, 63), heart("e", 4, 64)],
  },
  {
    id: "weight",
    type: "weight",
    needs: ["weight"],
    samples: [sample("weight", "weight", at(8), { value: 70.5, unit: "kg", manual: true })],
  },
  {
    id: "pressure",
    type: "bloodPressure",
    needs: ["bloodPressure"],
    samples: [
      sample("pressure", "bloodPressure", at(8), {
        parts: [
          { type: "bloodPressureSystolic", value: 120, unit: "mmHg" },
          { type: "bloodPressureDiastolic", value: 80, unit: "mmHg" },
        ],
      }),
    ],
  },
  {
    id: "food",
    type: "food",
    needs: ["protein", "dietaryEnergy"],
    samples: [
      sample("food", "food", at(13), {
        name: "Lentil soup",
        parts: [
          { type: "dietaryEnergy", value: 350, unit: "kcal" },
          { type: "protein", value: 18, unit: "g" },
        ],
        metadata: [{ key: "meal", value: "lunch" }],
      }),
    ],
  },
  {
    id: "mindful",
    type: "mindfulMinutes",
    needs: ["mindfulMinutes"],
    samples: [sample("mindful", "mindfulMinutes", at(7), { end: at(7, 10) })],
  },
  {
    id: "sleep",
    type: "sleep",
    needs: ["sleep"],
    samples: [
      sample("sleep.core", "sleep", at(1), { end: at(3), category: "core" }),
      sample("sleep.deep", "sleep", at(3), { end: at(4), category: "deep" }),
      sample("sleep.awake", "sleep", at(4), { end: at(4, 15), category: "awake" }),
      sample("sleep.rem", "sleep", at(4, 15), { end: at(5), category: "rem" }),
    ],
  },
];

export const WORKOUT = {
  activity: "running",
  start: at(10, 0, 11),
  end: at(10, 30, 11),
  energy: 300,
  distance: 5000,
  indoor: false,
  zone: ZONE,
  manual: null,
  syncId: `${SYNC}workout`,
  syncVersion: 1,
  metadata: [{ key: "shoe", value: "blue" }],
};
export const WORKOUT_NEEDS = ["workouts", "activeEnergy", "distance"];

/** Saved one at a time, to make the change stream speak. */
export const EXTRA = [
  sample("water", "water", at(9), { value: 250, unit: "mL" }),
  sample("weight.later", "weight", at(9), { value: 70.4, unit: "kg" }),
];

export const READ = [
  "steps", "water", "weight", "heartRate", "bloodPressure", "protein", "dietaryEnergy", "mindfulMinutes", "sleep",
  "workouts", "workoutRoutes", "activeEnergy", "distance", "electrocardiogram", "heartbeat", "activityRings",
  "birthDate", "sex", "bloodType",
];
export const WRITE = [
  "steps", "water", "weight", "heartRate", "bloodPressure", "protein", "dietaryEnergy", "mindfulMinutes", "sleep",
  "workouts", "activeEnergy", "distance",
];
