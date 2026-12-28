/**
 * The words of the page of a shared program. They follow the app, so that a program reads the same on both sides:
 * `TrainText+Routines.swift`, `SetDurationText`, `PulseFormat`, `PulseIntervalText` and `SupersetLabel`, with the
 * English of their string catalogs. The page prints the numbers of the link as they are written: it does not bring
 * them back into the bounds of the editor, which the app does when it adds the program.
 */
import type { Locale } from "@/lib/i18n";
import type { SharedDay, SharedExercise, SharedIntervals, SharedProgram } from "./program";

const EN_DASH = "\u2013";

const WORDS = {
  fr: {
    perSet: (range: string) => `Par série · ${range}`,
    runTypes: { easy: "Sortie facile", intervals: "Fractionné", long: "Sortie longue" } as Record<string, string>,
    run: "Course",
    recovery: (series: string, rest: string) => `${series}, récup ${rest}`,
    minutesAndSeconds: (minutes: number, seconds: string) => `${minutes} min ${seconds}`,
    hours: (hours: number) => `${hours} h`,
    hoursAndMinutes: (hours: number, minutes: string) => `${hours} h ${minutes}`,
    decimalMark: ",",
    weekdays: ["lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"],
    notInTheWeek: "Hors semaine type",
    sessionsPerWeek: (count: number) => `${count} ${count === 1 ? "séance" : "séances"} par semaine`,
  },
  en: {
    perSet: (range: string) => `Per set · ${range}`,
    runTypes: { easy: "Easy run", intervals: "Intervals", long: "Long run" } as Record<string, string>,
    run: "Run",
    recovery: (series: string, rest: string) => `${series}, recovery ${rest}`,
    minutesAndSeconds: (minutes: number, seconds: string) => `${minutes} min ${seconds} s`,
    hours: (hours: number) => `${hours}h`,
    hoursAndMinutes: (hours: number, minutes: string) => `${hours}h ${minutes}m`,
    decimalMark: ".",
    weekdays: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"],
    notInTheWeek: "Not in the weekly plan",
    sessionsPerWeek: (count: number) => `${count} ${count === 1 ? "workout" : "workouts"} per week`,
  },
} satisfies Record<Locale, unknown>;

const twoDigits = (value: number) => (value < 10 ? `0${value}` : `${value}`);

/** « 7,5 », « 1,25 », « 8 »: no superfluous decimal, the decimal mark of the language (`PulseFormat.decimal`). */
function decimal(value: number, maxFractionDigits: number, locale: Locale): string {
  return `${Number(value.toFixed(maxFractionDigits))}`.replace(".", WORDS[locale].decimalMark);
}

/** « 45 s », « 2 min », « 2 min 45 », « 1 min 05 »; "2 min 45 s" in English (`PulseFormat.restDuration`). */
function shortDuration(seconds: number, locale: Locale): string {
  const minutes = Math.trunc(seconds / 60);
  const rest = seconds % 60;
  if (minutes === 0) return `${rest} s`;
  if (rest === 0) return `${minutes} min`;
  return WORDS[locale].minutesAndSeconds(minutes, twoDigits(rest));
}

/** « 45 min », « 1 h », « 1 h 05 »; "1h", "1h 05m" in English (`PulseFormat.duration(minutes:)`). */
function longDuration(minutes: number, locale: Locale): string {
  const hours = Math.trunc(minutes / 60);
  const rest = minutes % 60;
  if (hours === 0) return `${rest} min`;
  if (rest === 0) return WORDS[locale].hours(hours);
  return WORDS[locale].hoursAndMinutes(hours, twoDigits(rest));
}

/** True for a duration said in whole minutes: one minute or more, with no seconds (`SetDurationText.isInMinutes`). */
const isInMinutes = (seconds: number) => seconds >= 60 && seconds % 60 === 0;

/** « 8–12 », « 8 »; counted in time, « 30–60 s », « 45 s », or « 10–20 min » when both bounds are whole minutes. */
function range(low: number, high: number, timed: boolean): string {
  const inMinutes = timed && isInMinutes(low) && isInMinutes(high);
  const scale = inMinutes ? 60 : 1;
  const values = low === high ? `${low / scale}` : `${low / scale}${EN_DASH}${high / scale}`;
  if (!timed) return values;
  return `${values} ${inMinutes ? "min" : "s"}`;
}

/**
 * « 4 × 6–10 », « 3 × 8 », « Par série · 8–12 » when each set has its own range; « 3 × 30–45 s » for an exercise
 * counted in time. An inverted range is printed in order.
 */
export function exerciseVolume(exercise: SharedExercise, timed: boolean, locale: Locale): string {
  const low = Math.min(exercise.repsMin, exercise.repsMax);
  const high = Math.max(exercise.repsMin, exercise.repsMax);
  const written = range(low, high, timed);
  return exercise.perSet ? WORDS[locale].perSet(written) : `${exercise.sets} × ${written}`;
}

/** « 400 m », « 1,5 km », « 45 s », « 1 min 30 » (`PulseIntervalText.length`). */
function effortLength(effort: SharedIntervals["effort"], locale: Locale): string {
  if ("seconds" in effort) return shortDuration(effort.seconds, locale);
  return effort.meters >= 1000 ? `${decimal(effort.meters / 1000, 2, locale)} km` : `${effort.meters} m`;
}

/** « 10 min + 6 × 400 m, récup 1 min 30 + 10 min »; with nothing around the efforts, « 4 × 3 min ». */
function intervalsSummary(intervals: SharedIntervals, locale: Locale): string {
  let series = `${intervals.repetitions} × ${effortLength(intervals.effort, locale)}`;
  if (intervals.recoverySeconds > 0 && intervals.repetitions > 1) {
    series = WORDS[locale].recovery(series, shortDuration(intervals.recoverySeconds, locale));
  }
  const parts = [series];
  if (intervals.warmupMinutes > 0) parts.unshift(longDuration(intervals.warmupMinutes, locale));
  if (intervals.cooldownMinutes > 0) parts.push(longDuration(intervals.cooldownMinutes, locale));
  return parts.join(" + ");
}

/** The blocks of a guided intervals run, otherwise its goal (the minutes win over the kilometers); `null` with neither. */
function runTarget({ run }: Extract<SharedDay, { kind: "run" }>, locale: Locale): string | null {
  if (run.type === "intervals" && run.intervals) return intervalsSummary(run.intervals, locale);
  if (run.minutes !== null) return `${run.minutes} min`;
  if (run.kilometers !== null) return `${decimal(run.kilometers, 1, locale)} km`;
  return null;
}

/**
 * « Sortie facile · 40 min »: the type of a run, then its goal or the blocks of its intervals. The type is left out
 * when the day already has that name, and « Course » stands in for a type this version does not know, or when
 * nothing is left to say.
 */
export function runSummary(day: Extract<SharedDay, { kind: "run" }>, locale: Locale): string {
  const words = WORDS[locale];
  const known = Object.prototype.hasOwnProperty.call(words.runTypes, day.run.type);
  const type = known ? words.runTypes[day.run.type] : words.run;
  const target = runTarget(day, locale);
  const parts = [...(type === day.name ? [] : [type]), ...(target === null ? [] : [target])];
  return parts.length === 0 ? words.run : parts.join(" · ");
}

/** « A » for the first superset of a day, « B » for the second; after « Z », the number of the superset. */
function supersetLetter(block: number): string {
  const letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
  return block < letters.length ? letters[block] : `${block + 1}`;
}

/**
 * The markers of the supersets of a day, from the group of each exercise in order: « A1 », « A2 » for the first,
 * « B1 », « B2 » for the next. Only consecutive exercises of the same group, at least two, get one
 * (`SupersetLabel.labels`).
 */
export function supersetLabels(groups: (number | null)[]): (string | null)[] {
  const labels: (string | null)[] = groups.map(() => null);
  let block = 0;
  let start = 0;
  while (start < groups.length) {
    let end = start + 1;
    while (end < groups.length && groups[end] === groups[start]) end += 1;
    if (groups[start] !== null && end - start >= 2) {
      for (let position = start; position < end; position += 1) {
        labels[position] = `${supersetLetter(block)}${position - start + 1}`;
      }
      block += 1;
    }
    start = end;
  }
  return labels;
}

/** The weekdays that schedule the day `dayIndex`, Monday being 0. */
export function weekdaysOf(program: SharedProgram, dayIndex: number): number[] {
  return program.week.flatMap((entry, weekday) => (entry === dayIndex ? [weekday] : []));
}

/** « Lundi, vendredi »; « Hors semaine type » for a day that no weekday schedules. */
export function scheduleLabel(weekdays: number[], locale: Locale): string {
  const words = WORDS[locale];
  if (weekdays.length === 0) return words.notInTheWeek;
  const names = weekdays.map((weekday) => words.weekdays[weekday]).join(", ");
  return names.charAt(0).toUpperCase() + names.slice(1);
}

/** The number of training days in the week of the program. */
export function sessionsPerWeek(program: SharedProgram): number {
  return program.week.filter((entry) => entry !== null).length;
}

/** « 4 séances par semaine », « 1 séance par semaine »; `null` for a week with no training day. */
export function sessionsPerWeekText(count: number, locale: Locale): string | null {
  return count > 0 ? WORDS[locale].sessionsPerWeek(count) : null;
}

/**
 * The days of the program as the page lists them: in the order of the week (each day at its first weekday), then the
 * days that no weekday schedules, in the order of the link.
 */
export function daysInWeekOrder(program: SharedProgram): number[] {
  const scheduled = program.week.filter((entry): entry is number => entry !== null);
  const all = program.days.map((_, index) => index);
  return [...new Set([...scheduled, ...all])];
}
