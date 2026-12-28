import { describe, expect, it } from "vitest";
import { parseSharedProgram, type SharedDay, type SharedExercise, type SharedProgram, type SharedRun } from "./program";
import { EXAMPLE_PAYLOAD } from "./testing";
import {
  daysInWeekOrder,
  exerciseVolume,
  runSummary,
  scheduleLabel,
  sessionsPerWeek,
  sessionsPerWeekText,
  supersetLabels,
  weekdaysOf,
} from "./text";

const exercise = (overrides: Partial<SharedExercise> = {}): SharedExercise => ({
  source: { kind: "catalog", id: "bench-press-barbell" },
  sets: 4,
  repsMin: 6,
  repsMax: 10,
  targetRPE: 8,
  restSeconds: 120,
  supersetGroup: null,
  perSet: false,
  ...overrides,
});

const runDay = (name: string, run: Partial<SharedRun> = {}): Extract<SharedDay, { kind: "run" }> => ({
  kind: "run",
  name,
  run: { type: "easy", minutes: null, kilometers: null, intervals: null, ...run },
});

const strengthDay = (name: string): SharedDay => ({ kind: "strength", name, exercises: [] });

const program = (week: (number | null)[], dayCount: number): SharedProgram => ({
  name: "Programme",
  week,
  days: Array.from({ length: dayCount }, (_, index) => strengthDay(`Jour ${index + 1}`)),
});

const REST = null;
const example = parseSharedProgram(EXAMPLE_PAYLOAD) as SharedProgram;

describe("exerciseVolume", () => {
  it("prints the sets and the range of repetitions, the same in both languages", () => {
    expect(exerciseVolume(exercise(), false, "fr")).toBe("4 × 6–10");
    expect(exerciseVolume(exercise(), false, "en")).toBe("4 × 6–10");
  });

  it("prints one number when the two bounds are equal", () => {
    expect(exerciseVolume(exercise({ sets: 3, repsMin: 8, repsMax: 8 }), false, "fr")).toBe("3 × 8");
  });

  it("prints an inverted range in order", () => {
    expect(exerciseVolume(exercise({ repsMin: 12, repsMax: 8 }), false, "fr")).toBe("4 × 8–12");
    expect(exerciseVolume(exercise({ repsMin: 60, repsMax: 30 }), true, "fr")).toBe("4 × 30–60 s");
  });

  it("says the range covers sets that each have their own", () => {
    const perSet = exercise({ sets: 3, repsMin: 8, repsMax: 12, perSet: true });
    expect(exerciseVolume(perSet, false, "fr")).toBe("Par série · 8–12");
    expect(exerciseVolume(perSet, false, "en")).toBe("Per set · 8–12");
    expect(exerciseVolume({ ...perSet, repsMin: 30, repsMax: 45 }, true, "en")).toBe("Per set · 30–45 s");
  });

  it("prints seconds for an exercise counted in time", () => {
    expect(exerciseVolume(exercise({ sets: 3, repsMin: 30, repsMax: 45 }), true, "fr")).toBe("3 × 30–45 s");
    expect(exerciseVolume(exercise({ sets: 3, repsMin: 30, repsMax: 45 }), true, "en")).toBe("3 × 30–45 s");
    expect(exerciseVolume(exercise({ sets: 3, repsMin: 45, repsMax: 45 }), true, "fr")).toBe("3 × 45 s");
    expect(exerciseVolume(exercise({ sets: 3, repsMin: 30, repsMax: 60 }), true, "fr")).toBe("3 × 30–60 s");
    expect(exerciseVolume(exercise({ sets: 3, repsMin: 60, repsMax: 90 }), true, "fr")).toBe("3 × 60–90 s");
  });

  it("prints minutes when both bounds are whole minutes", () => {
    expect(exerciseVolume(exercise({ sets: 2, repsMin: 600, repsMax: 1200 }), true, "fr")).toBe("2 × 10–20 min");
    expect(exerciseVolume(exercise({ sets: 2, repsMin: 600, repsMax: 1200 }), true, "en")).toBe("2 × 10–20 min");
    expect(exerciseVolume(exercise({ sets: 4, repsMin: 60, repsMax: 60 }), true, "fr")).toBe("4 × 1 min");
  });

  it("prints the numbers as they are written, even outside the bounds of the app", () => {
    expect(exerciseVolume(exercise({ sets: 40, repsMin: 2, repsMax: 500 }), false, "fr")).toBe("40 × 2–500");
    expect(exerciseVolume(exercise({ sets: 0, repsMin: 0, repsMax: 0 }), true, "fr")).toBe("0 × 0 s");
  });
});

describe("runSummary", () => {
  it("names the type of the run and gives its goal in minutes", () => {
    expect(runSummary(runDay("Footing", { type: "easy", minutes: 40 }), "fr")).toBe("Sortie facile · 40 min");
    expect(runSummary(runDay("Footing", { type: "easy", minutes: 40 }), "en")).toBe("Easy run · 40 min");
    expect(runSummary(runDay("Dimanche", { type: "long", minutes: 90 }), "fr")).toBe("Sortie longue · 90 min");
    expect(runSummary(runDay("Sunday", { type: "long", minutes: 90 }), "en")).toBe("Long run · 90 min");
    expect(runSummary(runDay("Piste", { type: "intervals", minutes: 35 }), "fr")).toBe("Fractionné · 35 min");
    expect(runSummary(runDay("Track", { type: "intervals", minutes: 35 }), "en")).toBe("Intervals · 35 min");
  });

  it("gives a goal in kilometers with the decimal mark of the language", () => {
    expect(runSummary(runDay("Footing", { kilometers: 7.5 }), "fr")).toBe("Sortie facile · 7,5 km");
    expect(runSummary(runDay("Footing", { kilometers: 7.5 }), "en")).toBe("Easy run · 7.5 km");
    expect(runSummary(runDay("Footing", { kilometers: 12 }), "fr")).toBe("Sortie facile · 12 km");
    expect(runSummary(runDay("Footing", { kilometers: 21.097 }), "en")).toBe("Easy run · 21.1 km");
  });

  it("gives the minutes when a run has both goals, as the app does", () => {
    expect(runSummary(runDay("Footing", { minutes: 40, kilometers: 7.5 }), "fr")).toBe("Sortie facile · 40 min");
  });

  it("leaves the type out when the day already has that name", () => {
    expect(runSummary(runDay("Sortie facile", { type: "easy", minutes: 40 }), "fr")).toBe("40 min");
    expect(runSummary(runDay("Easy run", { type: "easy", minutes: 40 }), "en")).toBe("40 min");
    // A French link read on the English page: the name of the day is not the English name of the type.
    expect(runSummary(runDay("Sortie facile", { type: "easy", minutes: 40 }), "en")).toBe("Easy run · 40 min");
  });

  it("names the type alone when the run has no goal", () => {
    expect(runSummary(runDay("Footing", { type: "long" }), "fr")).toBe("Sortie longue");
    expect(runSummary(runDay("Jog", { type: "long" }), "en")).toBe("Long run");
  });

  it("says « Course » when nothing is left to say", () => {
    expect(runSummary(runDay("Sortie facile", { type: "easy" }), "fr")).toBe("Course");
    expect(runSummary(runDay("Easy run", { type: "easy" }), "en")).toBe("Run");
  });

  it("says « Course » for a type it does not know, and keeps the goal", () => {
    expect(runSummary(runDay("Tempo", { type: "tempo", minutes: 30 }), "fr")).toBe("Course · 30 min");
    expect(runSummary(runDay("Tempo", { type: "tempo", minutes: 30 }), "en")).toBe("Run · 30 min");
    expect(runSummary(runDay("Tempo", { type: "" }), "fr")).toBe("Course");
    expect(runSummary(runDay("Tempo", { type: "constructor" }), "en")).toBe("Run");
    expect(runSummary(runDay("Course", { type: "" }), "fr")).toBe("Course");
  });

  it("gives the blocks of guided intervals in place of the goal", () => {
    const intervals = {
      warmupMinutes: 10,
      repetitions: 6,
      effort: { meters: 400 },
      recoverySeconds: 90,
      cooldownMinutes: 10,
    };
    expect(runSummary(runDay("Fractionné", { type: "intervals", minutes: 45, intervals }), "fr")).toBe(
      "10 min + 6 × 400 m, récup 1 min 30 + 10 min",
    );
    expect(runSummary(runDay("Intervals", { type: "intervals", intervals }), "en")).toBe(
      "10 min + 6 × 400 m, recovery 1 min 30 s + 10 min",
    );
    expect(runSummary(runDay("Piste", { type: "intervals", intervals }), "fr")).toBe(
      "Fractionné · 10 min + 6 × 400 m, récup 1 min 30 + 10 min",
    );
  });

  it("leaves out a warm-up, a recovery or a cool-down of zero", () => {
    const bare = { warmupMinutes: 0, repetitions: 4, effort: { seconds: 180 }, recoverySeconds: 0, cooldownMinutes: 0 };
    expect(runSummary(runDay("Fractionné", { type: "intervals", intervals: bare }), "fr")).toBe("4 × 3 min");
    expect(runSummary(runDay("Fractionné", { type: "intervals", intervals: { ...bare, cooldownMinutes: 5 } }), "fr")).toBe(
      "4 × 3 min + 5 min",
    );
  });

  it("gives no recovery after a single repetition", () => {
    const single = { warmupMinutes: 15, repetitions: 1, effort: { meters: 3000 }, recoverySeconds: 120, cooldownMinutes: 0 };
    expect(runSummary(runDay("Fractionné", { type: "intervals", intervals: single }), "fr")).toBe("15 min + 1 × 3 km");
  });

  it("writes efforts and recoveries as the app does", () => {
    const with_ = (effort: { seconds: number } | { meters: number }, recoverySeconds: number) => ({
      warmupMinutes: 0,
      repetitions: 8,
      effort,
      recoverySeconds,
      cooldownMinutes: 0,
    });
    const summary = (effort: { seconds: number } | { meters: number }, recovery: number, locale: "fr" | "en") =>
      runSummary(runDay(locale === "fr" ? "Fractionné" : "Intervals", { type: "intervals", intervals: with_(effort, recovery) }), locale);
    expect(summary({ seconds: 30 }, 30, "fr")).toBe("8 × 30 s, récup 30 s");
    expect(summary({ seconds: 30 }, 30, "en")).toBe("8 × 30 s, recovery 30 s");
    expect(summary({ seconds: 165 }, 65, "fr")).toBe("8 × 2 min 45, récup 1 min 05");
    expect(summary({ seconds: 165 }, 65, "en")).toBe("8 × 2 min 45 s, recovery 1 min 05 s");
    expect(summary({ seconds: 120 }, 60, "en")).toBe("8 × 2 min, recovery 1 min");
    expect(summary({ meters: 1000 }, 120, "fr")).toBe("8 × 1 km, récup 2 min");
    expect(summary({ meters: 1500 }, 120, "fr")).toBe("8 × 1,5 km, récup 2 min");
    expect(summary({ meters: 1250 }, 120, "en")).toBe("8 × 1.25 km, recovery 2 min");
    expect(summary({ meters: 800 }, 0, "en")).toBe("8 × 800 m");
  });

  it("writes a long warm-up in hours, as the app does", () => {
    const long = { warmupMinutes: 65, repetitions: 2, effort: { meters: 400 }, recoverySeconds: 0, cooldownMinutes: 60 };
    expect(runSummary(runDay("Fractionné", { type: "intervals", intervals: long }), "fr")).toBe("1 h 05 + 2 × 400 m + 1 h");
    expect(runSummary(runDay("Intervals", { type: "intervals", intervals: long }), "en")).toBe("1h 05m + 2 × 400 m + 1h");
  });

  it("keeps the goal of a run that is not of the intervals type, even with blocks", () => {
    const intervals = { warmupMinutes: 10, repetitions: 6, effort: { meters: 400 }, recoverySeconds: 90, cooldownMinutes: 10 };
    expect(runSummary(runDay("Footing", { type: "easy", minutes: 40, intervals }), "fr")).toBe("Sortie facile · 40 min");
  });
});

describe("supersetLabels", () => {
  it("marks consecutive exercises of the same group: A1, A2, then B1, B2", () => {
    expect(supersetLabels([1, 1, 1, 2, 2])).toEqual(["A1", "A2", "A3", "B1", "B2"]);
  });

  it("leaves an exercise alone in its group without a marker", () => {
    expect(supersetLabels([null, 1, null, 2, 2, 3])).toEqual([null, null, null, "A1", "A2", null]);
  });

  it("does not join two parts of a group that another exercise separates", () => {
    expect(supersetLabels([1, 1, null, 1, 1])).toEqual(["A1", "A2", null, "B1", "B2"]);
    expect(supersetLabels([1, 2, 1])).toEqual([null, null, null]);
  });

  it("does not join exercises without a group", () => {
    expect(supersetLabels([null, null, null])).toEqual([null, null, null]);
    expect(supersetLabels([])).toEqual([]);
  });

  it("goes on with the number of the group after the letter Z", () => {
    const groups = Array.from({ length: 54 }, (_, index) => Math.floor(index / 2));
    const labels = supersetLabels(groups);
    expect(labels.slice(50)).toEqual(["Z1", "Z2", "271", "272"]);
  });
});

describe("the week", () => {
  it("gives the weekdays of a day, Monday being 0", () => {
    expect(weekdaysOf(example, 0)).toEqual([0, 4]);
    expect(weekdaysOf(example, 1)).toEqual([2]);
    expect(weekdaysOf(example, 2)).toEqual([6]);
    expect(weekdaysOf(example, 3)).toEqual([]);
  });

  it("writes the weekdays of a day", () => {
    expect(scheduleLabel([0, 4], "fr")).toBe("Lundi, vendredi");
    expect(scheduleLabel([0, 4], "en")).toBe("Monday, Friday");
    expect(scheduleLabel([6], "fr")).toBe("Dimanche");
    expect(scheduleLabel([1, 2, 3, 5, 6], "fr")).toBe("Mardi, mercredi, jeudi, samedi, dimanche");
    expect(scheduleLabel([1, 2, 3, 5, 6], "en")).toBe("Tuesday, Wednesday, Thursday, Saturday, Sunday");
  });

  it("says a day no weekday schedules is outside the week", () => {
    expect(scheduleLabel([], "fr")).toBe("Hors semaine type");
    expect(scheduleLabel([], "en")).toBe("Not in the weekly plan");
  });

  it("counts the training days of the week", () => {
    expect(sessionsPerWeek(example)).toBe(4);
    expect(sessionsPerWeek(program([0, 0, 0, 0, 0, 0, 0], 1))).toBe(7);
    expect(sessionsPerWeek(program([REST, REST, REST, REST, REST, REST, REST], 2))).toBe(0);
  });

  it("writes the training days of the week", () => {
    expect(sessionsPerWeekText(4, "fr")).toBe("4 séances par semaine");
    expect(sessionsPerWeekText(4, "en")).toBe("4 workouts per week");
    expect(sessionsPerWeekText(1, "fr")).toBe("1 séance par semaine");
    expect(sessionsPerWeekText(1, "en")).toBe("1 workout per week");
  });

  it("lists the days in the order of the week, then those no weekday schedules, in the order of the link", () => {
    expect(daysInWeekOrder(example)).toEqual([0, 1, 2]);
    expect(daysInWeekOrder(program([2, REST, 0, REST, 2, REST, REST], 4))).toEqual([2, 0, 1, 3]);
    expect(daysInWeekOrder(program([REST, REST, REST, REST, REST, REST, 1], 2))).toEqual([1, 0]);
  });

  it("has nothing to say about a week with no training day, and still lists every day", () => {
    const empty = program([REST, REST, REST, REST, REST, REST, REST], 3);
    expect(sessionsPerWeekText(sessionsPerWeek(empty), "fr")).toBeNull();
    expect(sessionsPerWeekText(sessionsPerWeek(empty), "en")).toBeNull();
    expect(daysInWeekOrder(empty)).toEqual([0, 1, 2]);
    expect(daysInWeekOrder(empty).map((day) => scheduleLabel(weekdaysOf(empty, day), "fr"))).toEqual([
      "Hors semaine type",
      "Hors semaine type",
      "Hors semaine type",
    ]);
  });
});
