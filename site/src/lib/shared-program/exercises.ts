import type { Locale } from "@/lib/i18n";
import names from "./exercise-names.json";

/**
 * The exercises of the app's catalog, by identifier: generated from Packages/PulseContent by
 * scripts/exercise-names.mjs (« npm run exercise-names »), and checked against it by a test.
 */
const NAMES: Record<string, { fr: string; en: string; timed?: boolean }> = names;

/** An identifier comes from a link: « constructor » must not find what every object inherits. */
const known = (id: string) => Object.prototype.hasOwnProperty.call(NAMES, id);

/** The name of a catalog exercise in the language of the page; `null` for an identifier this site does not know. */
export function exerciseName(id: string, locale: Locale): string | null {
  return known(id) ? NAMES[id][locale] : null;
}

/** True for a catalog exercise counted in time (a plank, a cardio machine): its range is in seconds, not in reps. */
export function isTimedExercise(id: string): boolean {
  return known(id) && NAMES[id].timed === true;
}
