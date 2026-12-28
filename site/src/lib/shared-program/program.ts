/**
 * The content of a shared program link, as the page of the site displays it.
 *
 * The format is the one of docs/superpowers/specs/2026-12-26-program-share-link-design.md (§5). The app repairs what
 * it reads (bounds, supersets, exercises it does not know). The page only displays: it applies the limits and the
 * checks on the shape, keeps the numbers as they are written and never drops a day or an exercise.
 */

/** The limits both sides apply (§5.3). The app holds the same values. */
export const SHARE_LIMITS = {
  /**
   * What follows `#` in the address, `v1.` included, in characters. A reader measures the fragment and not the whole
   * address, which changes with the page, its language and what an app adds to it.
   */
  fragmentLength: 8000,
  /** The JSON once inflated, in bytes. */
  jsonBytes: 100_000,
  days: 20,
  exercisesPerDay: 30,
  customExercises: 40,
  /** The ranges per set of one exercise. */
  setTargets: 10,
  /** A name (program, day, custom exercise) is cut there. */
  nameLength: 80,
} as const;

/** Where the name of an exercise comes from: the catalog of the app, the link itself, or nowhere. */
export type SharedExerciseSource =
  | { kind: "catalog"; id: string }
  | { kind: "custom"; name: string; timed: boolean }
  | { kind: "unknown" };

export type SharedExercise = {
  source: SharedExerciseSource;
  sets: number;
  /** Repetitions, or seconds for an exercise counted in time. */
  repsMin: number;
  repsMax: number;
  targetRPE: number;
  restSeconds: number;
  /** Consecutive exercises of the same group are done as a superset. */
  supersetGroup: number | null;
  /** The link gives a range for each set: `repsMin` and `repsMax` then cover all of them. */
  perSet: boolean;
};

export type SharedIntervals = {
  warmupMinutes: number;
  repetitions: number;
  effort: { seconds: number } | { meters: number };
  recoverySeconds: number;
  cooldownMinutes: number;
};

export type SharedRun = {
  /** `easy`, `intervals` or `long` today; kept as written, a later version may add one. */
  type: string;
  minutes: number | null;
  kilometers: number | null;
  intervals: SharedIntervals | null;
};

export type SharedDay =
  | { kind: "strength"; name: string; exercises: SharedExercise[] }
  | { kind: "run"; name: string; run: SharedRun };

export type SharedProgram = {
  /** Empty when the link gives none: the page then shows its own words. */
  name: string;
  /** Monday to Sunday: an index into `days`, or `null` for a rest day. */
  week: (number | null)[];
  days: SharedDay[];
};

const DAYS_IN_A_WEEK = 7;
/** A row holds at least the exercise, the sets, the two bounds, the effort and the rest. */
const REQUIRED_ROW_VALUES = 6;

type JsonObject = Record<string, unknown>;
type CustomExercise = { name: string; timed: boolean };

/** Thrown by the readers below on a value of the wrong type or a limit exceeded; never leaves this file. */
class UnreadableContent extends Error {}

function refuse(): never {
  throw new UnreadableContent();
}

function object(value: unknown): JsonObject {
  return typeof value === "object" && value !== null && !Array.isArray(value) ? (value as JsonObject) : refuse();
}

function list(value: unknown, longest: number): unknown[] {
  return Array.isArray(value) && value.length <= longest ? value : refuse();
}

function integer(value: unknown): number {
  return typeof value === "number" && Number.isSafeInteger(value) ? value : refuse();
}

function number(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ? value : refuse();
}

function text(value: unknown): string {
  return typeof value === "string" ? value : refuse();
}

function boolean(value: unknown): boolean {
  return typeof value === "boolean" ? value : refuse();
}

/** A key that may be left out: missing or `null` reads as `null`, anything else must have the right type. */
function optional<T>(value: unknown, read: (value: unknown) => T): T | null {
  return value === undefined || value === null ? null : read(value);
}

/** Controls, line and paragraph separators, and the direction overrides that could reorder the text around a name. */
const CHARACTERS_KEPT_OUT_OF_NAMES = /[\p{Cc}\u2028\u2029\u202A-\u202E\u2066-\u2069]/gu;

/**
 * A name as the page may print it: on one line, without direction overrides, trimmed and cut at
 * `SHARE_LIMITS.nameLength` code points, then trimmed again at its end. A code point is never cut in two, but an emoji
 * made of several joined code points can be: the app must cut at the same place (§5.4), and the fixtures hold such
 * names. `trim` also removes no-break spaces and byte order marks.
 */
export function cleanName(value: string): string {
  const onOneLine = value.replace(CHARACTERS_KEPT_OUT_OF_NAMES, " ").trim();
  return Array.from(onOneLine).slice(0, SHARE_LIMITS.nameLength).join("").trimEnd();
}

function name(value: unknown): string {
  return cleanName(optional(value, text) ?? "");
}

function customExercise(value: unknown): CustomExercise {
  const entry = object(value);
  return { name: name(entry.n), timed: optional(entry.td, boolean) ?? false };
}

function source(reference: unknown, customExercises: CustomExercise[]): SharedExerciseSource {
  if (typeof reference === "string") return { kind: "catalog", id: reference };
  const index = integer(reference);
  const custom = index >= 0 ? customExercises[index] : undefined;
  return custom && custom.name !== "" ? { kind: "custom", ...custom } : { kind: "unknown" };
}

function setTarget(value: unknown): [number, number] {
  const pair = list(value, 2);
  return pair.length === 2 ? [integer(pair[0]), integer(pair[1])] : refuse();
}

function exercise(value: unknown, customExercises: CustomExercise[]): SharedExercise {
  const row = list(value, Number.POSITIVE_INFINITY);
  if (row.length < REQUIRED_ROW_VALUES) refuse();
  const [reference, sets, repsMin, repsMax, targetRPE, restSeconds, supersetGroup, setTargets] = row;
  const targets = optional(setTargets, (pairs) => list(pairs, SHARE_LIMITS.setTargets).map(setTarget));
  const setCount = integer(sets);
  return {
    source: source(reference, customExercises),
    sets: setCount,
    repsMin: integer(repsMin),
    repsMax: integer(repsMax),
    targetRPE: number(targetRPE),
    restSeconds: integer(restSeconds),
    supersetGroup: optional(supersetGroup, integer),
    perSet: targets !== null && targets.length === setCount,
  };
}

/** `null` when the link does not give enough to describe the intervals: the run is kept without them. */
function intervals(value: unknown): SharedIntervals | null {
  const guided = object(value);
  const warmupMinutes = optional(guided.wu, integer);
  const repetitions = optional(guided.n, integer);
  const seconds = optional(guided.es, integer);
  const meters = optional(guided.em, integer);
  const recoverySeconds = optional(guided.rec, integer);
  const cooldownMinutes = optional(guided.cd, integer);
  if (repetitions === null) return null;
  let effort: SharedIntervals["effort"];
  if (seconds !== null && meters === null) effort = { seconds };
  else if (meters !== null && seconds === null) effort = { meters };
  else return null;
  return {
    warmupMinutes: warmupMinutes ?? 0,
    repetitions,
    effort,
    recoverySeconds: recoverySeconds ?? 0,
    cooldownMinutes: cooldownMinutes ?? 0,
  };
}

function run(value: unknown): SharedRun {
  const planned = object(value);
  return {
    type: optional(planned.y, text) ?? "",
    minutes: optional(planned.m, integer),
    kilometers: optional(planned.km, number),
    intervals: optional(planned.i, intervals),
  };
}

function day(value: unknown, customExercises: CustomExercise[]): SharedDay {
  const entry = object(value);
  const dayName = name(entry.n);
  // Both keys are checked even though the exercises win: a value of the wrong type refuses the link wherever it is.
  const rows = optional(entry.x, (exercises) => list(exercises, SHARE_LIMITS.exercisesPerDay));
  const planned = optional(entry.r, run);
  if (rows) return { kind: "strength", name: dayName, exercises: rows.map((row) => exercise(row, customExercises)) };
  if (planned) return { kind: "run", name: dayName, run: planned };
  return refuse();
}

function weekEntry(value: unknown, dayCount: number): number | null {
  const index = optional(value, integer);
  return index !== null && index >= 0 && index < dayCount ? index : null;
}

/**
 * The program a version 1 link carries, from its parsed JSON. `null` when the content is not a valid version 1
 * program: a value of the wrong type, a limit exceeded, a week that does not have seven entries, no day.
 * A key this version does not know is ignored. Never throws.
 */
export function parseSharedProgram(value: unknown): SharedProgram | null {
  try {
    const content = object(value);
    const customExercises = (optional(content.c, (entries) => list(entries, SHARE_LIMITS.customExercises)) ?? []).map(
      customExercise,
    );
    const days = list(content.d, SHARE_LIMITS.days).map((entry) => day(entry, customExercises));
    const week = list(content.w, DAYS_IN_A_WEEK);
    if (days.length === 0 || week.length !== DAYS_IN_A_WEEK) return null;
    return { name: name(content.n), week: week.map((entry) => weekEntry(entry, days.length)), days };
  } catch {
    return null;
  }
}
