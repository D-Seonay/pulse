import { describe, expect, it } from "vitest";
import { cleanName, parseSharedProgram, SHARE_LIMITS, type SharedDay, type SharedExercise } from "./program";
import { EXAMPLE_PAYLOAD } from "./testing";

const REST = null;
const ROW = ["back-squat-barbell", 3, 8, 12, 8, 90];

/** The smallest valid content, with the keys of `overrides` replaced. */
function payload(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return { n: "Programme", w: [0, REST, REST, REST, REST, REST, REST], d: [{ n: "Jour", x: [ROW] }], ...overrides };
}

/** The content with one strength day made of `rows`. */
const withRows = (rows: unknown[], overrides: Record<string, unknown> = {}) =>
  payload({ d: [{ n: "Jour", x: rows }], ...overrides });

/** The content with one run day described by `run`. */
const withRun = (run: unknown) => payload({ d: [{ n: "Course", r: run }] });

function firstDay(value: unknown): SharedDay {
  const program = parseSharedProgram(value);
  if (!program) throw new Error("The content was expected to be readable.");
  return program.days[0];
}

function exercisesOf(value: unknown): SharedExercise[] {
  const day = firstDay(value);
  if (day.kind !== "strength") throw new Error("A strength day was expected.");
  return day.exercises;
}

function runOf(value: unknown) {
  const day = firstDay(value);
  if (day.kind !== "run") throw new Error("A run day was expected.");
  return day.run;
}

const many = <T,>(count: number, item: T): T[] => Array.from({ length: count }, () => item);

describe("parseSharedProgram", () => {
  it("reads the example of the design document", () => {
    expect(parseSharedProgram(EXAMPLE_PAYLOAD)).toEqual({
      name: "Haut / Bas",
      week: [0, null, 1, null, 0, null, 2],
      days: [
        {
          kind: "strength",
          name: "Haut",
          exercises: [
            {
              source: { kind: "catalog", id: "bench-press-barbell" },
              sets: 4,
              repsMin: 6,
              repsMax: 10,
              targetRPE: 8,
              restSeconds: 120,
              supersetGroup: null,
              perSet: false,
            },
            {
              source: { kind: "custom", name: "Tirage maison", timed: false },
              sets: 3,
              repsMin: 10,
              repsMax: 15,
              targetRPE: 8.5,
              restSeconds: 60,
              supersetGroup: null,
              perSet: false,
            },
          ],
        },
        {
          kind: "strength",
          name: "Bas",
          exercises: [
            {
              source: { kind: "catalog", id: "push-up" },
              sets: 3,
              repsMin: 8,
              repsMax: 12,
              targetRPE: 8,
              restSeconds: 90,
              supersetGroup: null,
              perSet: true,
            },
          ],
        },
        { kind: "run", name: "Footing", run: { type: "easy", minutes: 40, kilometers: null, intervals: null } },
      ],
    });
  });

  describe("the content as a whole", () => {
    it("reads the smallest valid content", () => {
      expect(parseSharedProgram(payload())).not.toBeNull();
    });

    it.each([null, undefined, [], "programme", 42, true])("refuses %j, which is not an object", (value) => {
      expect(parseSharedProgram(value)).toBeNull();
    });

    it("ignores a key it does not know, at every level", () => {
      const known = parseSharedProgram(payload({ c: [{ n: "Maison" }] }));
      const withUnknownKeys = parseSharedProgram({
        ...payload({ d: [{ n: "Jour", x: [ROW], later: 1 }], c: [{ n: "Maison", later: [] }] }),
        later: { any: "thing" },
      });
      expect(withUnknownKeys).toEqual(known);
      expect(known).not.toBeNull();
    });
  });

  describe("the program name", () => {
    it("is cleaned", () => {
      expect(parseSharedProgram(payload({ n: "  Haut\n/ Bas " }))?.name).toBe("Haut / Bas");
    });

    it.each([[undefined], [null]])("is empty when the key holds %j", (name) => {
      expect(parseSharedProgram(payload({ n: name }))?.name).toBe("");
    });

    it.each([42, true, ["Programme"], { fr: "Programme" }])("refuses a name that is %j", (name) => {
      expect(parseSharedProgram(payload({ n: name }))).toBeNull();
    });
  });

  describe("the week", () => {
    it("keeps the seven entries, Monday first", () => {
      const days = [{ x: [] }, { x: [] }, { x: [] }];
      expect(parseSharedProgram(payload({ w: [0, null, 1, null, 0, null, 2], d: days }))?.week).toEqual([
        0,
        null,
        1,
        null,
        0,
        null,
        2,
      ]);
    });

    it("reads a week with no training day", () => {
      expect(parseSharedProgram(payload({ w: many(7, REST) }))?.week).toEqual(many(7, null));
    });

    it("turns an index outside the days into a rest day", () => {
      expect(parseSharedProgram(payload({ w: [0, 1, -1, 20, REST, REST, REST] }))?.week).toEqual([
        0,
        null,
        null,
        null,
        null,
        null,
        null,
      ]);
    });

    it.each([
      ["no week", undefined],
      ["a week that is not a list", { 0: 0 }],
      ["six entries", many(6, REST)],
      ["eight entries", many(8, REST)],
      ["an entry that is a string", ["0", REST, REST, REST, REST, REST, REST]],
      ["an entry that is not a whole number", [0.5, REST, REST, REST, REST, REST, REST]],
      ["an entry that is a boolean", [false, REST, REST, REST, REST, REST, REST]],
    ])("refuses %s", (_, week) => {
      expect(parseSharedProgram(payload({ w: week }))).toBeNull();
    });
  });

  describe("the days", () => {
    it(`reads ${SHARE_LIMITS.days} days and refuses one more`, () => {
      const day = { n: "Jour", x: [ROW] };
      expect(parseSharedProgram(payload({ d: many(SHARE_LIMITS.days, day) }))?.days).toHaveLength(SHARE_LIMITS.days);
      expect(parseSharedProgram(payload({ d: many(SHARE_LIMITS.days + 1, day) }))).toBeNull();
    });

    it.each([
      ["no days", undefined],
      ["an empty list of days", []],
      ["days that are not a list", { 0: { x: [] } }],
      ["a day that is null", [null]],
      ["a day that is a list", [[]]],
      ["a day that is a string", ["Jour"]],
      ["a day with neither exercises nor a run", [{ n: "Jour" }]],
      ["exercises that are not a list", [{ n: "Jour", x: "squat" }]],
      ["exercises that are not a list, next to a run", [{ n: "Jour", x: {}, r: { y: "easy" } }]],
      ["a run that is a list", [{ n: "Jour", r: [] }]],
      ["a run that is a string", [{ n: "Jour", r: "easy" }]],
      ["a run that is a string, next to exercises", [{ n: "Jour", x: [], r: "easy" }]],
      ["a run with a value of the wrong type, next to exercises", [{ n: "Jour", x: [], r: { m: "40" } }]],
      ["a day name that is a number", [{ n: 3, x: [] }]],
    ])("refuses %s", (_, days) => {
      expect(parseSharedProgram(payload({ d: days }))).toBeNull();
    });

    it("reads a strength day with no exercise", () => {
      expect(firstDay(payload({ d: [{ n: "Jour", x: [] }] }))).toEqual({ kind: "strength", name: "Jour", exercises: [] });
    });

    it("reads a day with exercises as a strength day, even next to a run", () => {
      expect(firstDay(payload({ d: [{ n: "Jour", x: [ROW], r: { y: "easy" } }] })).kind).toBe("strength");
    });

    it("reads a day with a run, and exercises left empty with null, as a run day", () => {
      expect(firstDay(payload({ d: [{ n: "Jour", x: null, r: { y: "easy" } }] })).kind).toBe("run");
    });

    it("cleans the day name, and leaves it empty when it is missing", () => {
      expect(firstDay(payload({ d: [{ n: " Jambes\t", x: [] }] })).name).toBe("Jambes");
      expect(firstDay(payload({ d: [{ x: [] }] })).name).toBe("");
      expect(firstDay(payload({ d: [{ n: null, x: [] }] })).name).toBe("");
    });

    it(`reads ${SHARE_LIMITS.exercisesPerDay} exercises in a day and refuses one more`, () => {
      expect(exercisesOf(withRows(many(SHARE_LIMITS.exercisesPerDay, ROW)))).toHaveLength(SHARE_LIMITS.exercisesPerDay);
      expect(parseSharedProgram(withRows(many(SHARE_LIMITS.exercisesPerDay + 1, ROW)))).toBeNull();
    });
  });

  describe("an exercise row", () => {
    it("reads the six values of a row as they are written", () => {
      expect(exercisesOf(withRows([["plank", 12, 300, 30, 4.25, 1000]]))).toEqual([
        {
          source: { kind: "catalog", id: "plank" },
          sets: 12,
          repsMin: 300,
          repsMax: 30,
          targetRPE: 4.25,
          restSeconds: 1000,
          supersetGroup: null,
          perSet: false,
        },
      ]);
    });

    it("reads the superset group when it is given", () => {
      const rows = [
        [...ROW, 2],
        [...ROW, null],
      ];
      expect(exercisesOf(withRows(rows)).map((exercise) => exercise.supersetGroup)).toEqual([2, null]);
    });

    it("says the targets are per set when there is exactly one pair per set", () => {
      const pairs = [
        [10, 12],
        [8, 10],
        [6, 8],
      ];
      const rows = [
        [...ROW, null, pairs],
        [...ROW, null, pairs.slice(0, 2)],
        [...ROW, null, null],
        [...ROW, 1, pairs],
        [...ROW, null, []],
      ];
      expect(exercisesOf(withRows(rows)).map((exercise) => exercise.perSet)).toEqual([true, false, false, true, false]);
    });

    it(`reads ${SHARE_LIMITS.setTargets} pairs and refuses one more`, () => {
      const row = (pairs: number) => ["plank", pairs, 8, 12, 8, 90, null, many(pairs, [8, 12])];
      expect(exercisesOf(withRows([row(SHARE_LIMITS.setTargets)]))[0].perSet).toBe(true);
      expect(parseSharedProgram(withRows([row(SHARE_LIMITS.setTargets + 1)]))).toBeNull();
    });

    it("ignores what follows the eighth value", () => {
      const pairs = [
        [8, 12],
        [8, 12],
        [8, 12],
      ];
      expect(exercisesOf(withRows([[...ROW, 1, pairs, "later", { more: true }]]))).toEqual(
        exercisesOf(withRows([[...ROW, 1, pairs]])),
      );
    });

    it.each([
      ["a row that is not a list", { 0: "plank" }],
      ["a row that is a string", "plank"],
      ["a row of five values", ["plank", 3, 8, 12, 8]],
      ["an exercise that is a boolean", [true, 3, 8, 12, 8, 90]],
      ["an exercise that is null", [null, 3, 8, 12, 8, 90]],
      ["an exercise that is not a whole number", [0.5, 3, 8, 12, 8, 90]],
      ["sets written as text", ["plank", "3", 8, 12, 8, 90]],
      ["sets that are not a whole number", ["plank", 3.5, 8, 12, 8, 90]],
      ["a lower bound that is not a whole number", ["plank", 3, 8.5, 12, 8, 90]],
      ["an upper bound that is null", ["plank", 3, 8, null, 8, 90]],
      ["an effort written as text", ["plank", 3, 8, 12, "8", 90]],
      ["an effort that is null", ["plank", 3, 8, 12, null, 90]],
      ["a rest that is not a whole number", ["plank", 3, 8, 12, 8, 90.5]],
      ["a superset group written as text", ["plank", 3, 8, 12, 8, 90, "A"]],
      ["a superset group that is not a whole number", ["plank", 3, 8, 12, 8, 90, 1.5]],
      ["set targets that are not a list", ["plank", 3, 8, 12, 8, 90, null, "8-12"]],
      ["a set target that is not a list", ["plank", 3, 8, 12, 8, 90, null, [8, 12, 10]]],
      ["a set target with one value", ["plank", 1, 8, 12, 8, 90, null, [[8]]]],
      ["a set target with three values", ["plank", 1, 8, 12, 8, 90, null, [[8, 10, 12]]]],
      ["a set target that is not made of whole numbers", ["plank", 1, 8, 12, 8, 90, null, [[8, 12.5]]]],
    ])("refuses %s", (_, row) => {
      expect(parseSharedProgram(withRows([row]))).toBeNull();
    });

    it.each([Number.NaN, Number.POSITIVE_INFINITY, 2 ** 53])("refuses %s where a whole number is expected", (sets) => {
      expect(parseSharedProgram(withRows([["plank", sets, 8, 12, 8, 90]]))).toBeNull();
    });

    it.each([Number.NaN, Number.NEGATIVE_INFINITY])("refuses an effort of %s", (effort) => {
      expect(parseSharedProgram(withRows([["plank", 3, 8, 12, effort, 90]]))).toBeNull();
    });
  });

  describe("a custom exercise", () => {
    const customRow = (index: number) => [index, 3, 8, 12, 8, 90];

    it("is read by its place in the list, with its cleaned name", () => {
      const custom = [{ n: "Tirage maison" }, { n: " Gainage\nlesté ", td: true }, { n: "Fentes", td: false }];
      const sources = exercisesOf(withRows([customRow(1), customRow(0), customRow(2)], { c: custom })).map(
        (exercise) => exercise.source,
      );
      expect(sources).toEqual([
        { kind: "custom", name: "Gainage lesté", timed: true },
        { kind: "custom", name: "Tirage maison", timed: false },
        { kind: "custom", name: "Fentes", timed: false },
      ]);
    });

    it.each([
      ["a place after the last one", 1, [{ n: "Maison" }]],
      ["a negative place", -1, [{ n: "Maison" }]],
      ["no list of custom exercises", 0, undefined],
      ["a list left empty with null", 0, null],
      ["an entry without a name", 0, [{ td: true }]],
      ["an entry whose name is null", 0, [{ n: null }]],
      ["an entry whose name is only spaces", 0, [{ n: " \n " }]],
    ])("is unknown, and stays in the day, with %s", (_, index, custom) => {
      expect(exercisesOf(withRows([customRow(index)], { c: custom }))).toEqual([
        {
          source: { kind: "unknown" },
          sets: 3,
          repsMin: 8,
          repsMax: 12,
          targetRPE: 8,
          restSeconds: 90,
          supersetGroup: null,
          perSet: false,
        },
      ]);
    });

    it(`reads ${SHARE_LIMITS.customExercises} custom exercises and refuses one more`, () => {
      const entry = { n: "Maison" };
      expect(parseSharedProgram(payload({ c: many(SHARE_LIMITS.customExercises, entry) }))).not.toBeNull();
      expect(parseSharedProgram(payload({ c: many(SHARE_LIMITS.customExercises + 1, entry) }))).toBeNull();
    });

    it.each([
      ["custom exercises that are not a list", { 0: { n: "Maison" } }],
      ["a custom exercise that is null", [null]],
      ["a custom exercise that is a list", [["Maison"]]],
      ["a custom exercise that is a string", ["Maison"]],
      ["a custom exercise whose name is a number", [{ n: 12 }]],
      ["a custom exercise counted in time by a number", [{ n: "Maison", td: 1 }]],
      ["a custom exercise counted in time by a string", [{ n: "Maison", td: "true" }]],
    ])("refuses %s, even when no row uses it", (_, custom) => {
      expect(parseSharedProgram(payload({ c: custom }))).toBeNull();
    });
  });

  describe("a run", () => {
    it("reads the type and a target in minutes", () => {
      expect(runOf(withRun({ y: "long", m: 90 }))).toEqual({ type: "long", minutes: 90, kilometers: null, intervals: null });
    });

    it("reads a target in kilometers, which may have decimals", () => {
      expect(runOf(withRun({ y: "easy", km: 7.5 }))).toEqual({
        type: "easy",
        minutes: null,
        kilometers: 7.5,
        intervals: null,
      });
    });

    it("reads a run with nothing in it", () => {
      expect(runOf(withRun({}))).toEqual({ type: "", minutes: null, kilometers: null, intervals: null });
      expect(runOf(withRun({ y: null, m: null, km: null, i: null }))).toEqual({
        type: "",
        minutes: null,
        kilometers: null,
        intervals: null,
      });
    });

    it("keeps a type it does not know as it is written", () => {
      expect(runOf(withRun({ y: "tempo" })).type).toBe("tempo");
    });

    it("reads guided intervals with an effort in meters", () => {
      expect(runOf(withRun({ y: "intervals", i: { wu: 10, n: 6, em: 400, rec: 90, cd: 10 } })).intervals).toEqual({
        warmupMinutes: 10,
        repetitions: 6,
        effort: { meters: 400 },
        recoverySeconds: 90,
        cooldownMinutes: 10,
      });
    });

    it("reads guided intervals with an effort in seconds, and nothing around", () => {
      expect(runOf(withRun({ y: "intervals", i: { n: 8, es: 30 } })).intervals).toEqual({
        warmupMinutes: 0,
        repetitions: 8,
        effort: { seconds: 30 },
        recoverySeconds: 0,
        cooldownMinutes: 0,
      });
    });

    it.each([
      ["no number of repetitions", { es: 30 }],
      ["no effort", { n: 6 }],
      ["an effort in seconds and in meters at once", { n: 6, es: 30, em: 400 }],
      ["nothing", {}],
    ])("keeps the run and leaves the intervals out with %s", (_, intervals) => {
      expect(runOf(withRun({ y: "intervals", m: 45, i: intervals }))).toEqual({
        type: "intervals",
        minutes: 45,
        kilometers: null,
        intervals: null,
      });
    });

    it.each([
      ["a type that is a number", { y: 1 }],
      ["minutes that are not a whole number", { m: 40.5 }],
      ["minutes written as text", { m: "40" }],
      ["kilometers written as text", { km: "7,5" }],
      ["kilometers that are a boolean", { km: true }],
      ["intervals that are a list", { i: [] }],
      ["intervals that are a string", { i: "6 x 400" }],
      ["a warm-up that is not a whole number", { i: { wu: 7.5, n: 6, em: 400 } }],
      ["repetitions written as text", { i: { n: "6", em: 400 } }],
      ["an effort in seconds that is not a whole number", { i: { n: 6, es: 30.5 } }],
      ["an effort in meters written as text", { i: { n: 6, em: "400" } }],
      ["a recovery that is a boolean", { i: { n: 6, em: 400, rec: false } }],
      ["a cool-down that is a list", { i: { n: 6, em: 400, cd: [10] } }],
    ])("refuses %s", (_, run) => {
      expect(parseSharedProgram(withRun(run))).toBeNull();
    });
  });
});

describe("cleanName", () => {
  it("turns line breaks and direction overrides into spaces, then trims", () => {
    expect(cleanName("  Jour\n1\u202E ")).toBe("Jour 1");
  });

  it.each([
    ["a tab", "\t"],
    ["a carriage return", "\r"],
    ["a null character", "\u0000"],
    ["an escape", "\u001B"],
    ["a delete", "\u007F"],
    ["a C1 control", "\u0085"],
    ["a line separator", "\u2028"],
    ["a paragraph separator", "\u2029"],
    ["a left-to-right embedding", "\u202A"],
    ["a right-to-left override", "\u202E"],
    ["a left-to-right isolate", "\u2066"],
    ["a pop directional isolate", "\u2069"],
  ])("turns %s into a space", (_, character) => {
    expect(cleanName(`Haut${character}Bas`)).toBe("Haut Bas");
  });

  it("keeps accents, emoji and non-Latin scripts", () => {
    expect(cleanName("Séance épaules 💪 — دفع")).toBe("Séance épaules 💪 — دفع");
  });

  it(`keeps a name of ${SHARE_LIMITS.nameLength} characters whole`, () => {
    const name = "a".repeat(SHARE_LIMITS.nameLength);
    expect(cleanName(name)).toBe(name);
  });

  it(`cuts a longer name at ${SHARE_LIMITS.nameLength} characters`, () => {
    expect(cleanName("a".repeat(SHARE_LIMITS.nameLength + 1))).toBe("a".repeat(SHARE_LIMITS.nameLength));
  });

  it("counts an emoji of one code point as one character, and never cuts a code point in two", () => {
    const cut = cleanName("💪".repeat(SHARE_LIMITS.nameLength + 1));
    expect(cut).toBe("💪".repeat(SHARE_LIMITS.nameLength));
    expect(Array.from(cut)).toHaveLength(SHARE_LIMITS.nameLength);
  });

  it("leaves no space at the end of a cut name", () => {
    const name = `${"a".repeat(SHARE_LIMITS.nameLength - 1)} suite`;
    expect(cleanName(name)).toBe("a".repeat(SHARE_LIMITS.nameLength - 1));
  });

  it("is empty for a name made of spaces and control characters", () => {
    expect(cleanName(" \n\t\u202E ")).toBe("");
  });
});
