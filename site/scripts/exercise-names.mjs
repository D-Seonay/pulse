// Writes src/lib/shared-program/exercise-names.json: the names of the app's exercises, in French and in English, and
// which ones are counted in time. The page of a shared program (/p, /en/p) names the exercises of a link with it: the
// link only carries their identifiers.
//
// Usage: npm run exercise-names (in site/), after any change of the app's exercise catalog. A test fails while the
// file is out of date (src/lib/shared-program/exercises.test.ts).
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const CATALOG = join(here, "../../Packages/PulseContent/Sources/PulseContent/Resources/exercises.json");
const NAMES = join(here, "../src/lib/shared-program/exercise-names.json");

/**
 * What the page needs from the catalog: for each identifier, the two names, and `timed` for an exercise counted in
 * time (a plank, a cardio machine), whose range is in seconds.
 * @param {{ exercises: { id: string, name: { fr: string, en: string }, tracksDuration?: boolean }[] }} catalog
 * @returns {Record<string, { fr: string, en: string, timed?: true }>}
 */
export function exerciseNames(catalog) {
  return Object.fromEntries(
    catalog.exercises.map((exercise) => [
      exercise.id,
      { fr: exercise.name.fr, en: exercise.name.en, ...(exercise.tracksDuration === true ? { timed: true } : {}) },
    ]),
  );
}

// Only when run as a script: a test imports the function above without writing anything.
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const names = exerciseNames(JSON.parse(readFileSync(CATALOG, "utf8")));
  writeFileSync(NAMES, `${JSON.stringify(names, null, 2)}\n`);
  const timed = Object.values(names).filter((name) => name.timed).length;
  console.log(`${Object.keys(names).length} exercises written, ${timed} of them counted in time.`);
}
