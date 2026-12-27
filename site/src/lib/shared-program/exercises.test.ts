import { readFileSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { exerciseNames } from "../../../scripts/exercise-names.mjs";
import committedNames from "./exercise-names.json";
import { exerciseName, isTimedExercise } from "./exercises";
import fixtures from "./fixtures.json";
import { readShareLink } from "./read";

type CatalogExercise = { id: string; name: { fr: string; en: string }; tracksDuration?: boolean };

/** The worktree root: this file lives in site/src/lib/shared-program. */
const ROOT = path.resolve(import.meta.dirname, "../../../..");
const CATALOG = "Packages/PulseContent/Sources/PulseContent/Resources/exercises.json";
const catalog: { exercises: CatalogExercise[] } = JSON.parse(readFileSync(path.join(ROOT, CATALOG), "utf8"));

describe("the exercise names of the site", () => {
  it("are those of the app's catalog (run « npm run exercise-names » in site/ after a change of the catalog)", () => {
    expect(
      committedNames,
      `src/lib/shared-program/exercise-names.json is out of date with ${CATALOG}: run « npm run exercise-names » in site/.`,
    ).toEqual(exerciseNames(catalog));
  });

  it("name every exercise of the catalog in French and in English", () => {
    expect(catalog.exercises.length).toBeGreaterThan(100);
    for (const exercise of catalog.exercises) {
      expect(exerciseName(exercise.id, "fr"), exercise.id).toBe(exercise.name.fr);
      expect(exerciseName(exercise.id, "en"), exercise.id).toBe(exercise.name.en);
    }
    expect(Object.keys(committedNames)).toHaveLength(catalog.exercises.length);
  });

  it("know which exercises are counted in time, as the catalog does", () => {
    const timed = catalog.exercises.filter((exercise) => exercise.tracksDuration === true).map((exercise) => exercise.id);
    expect(catalog.exercises.filter((exercise) => isTimedExercise(exercise.id)).map((exercise) => exercise.id)).toEqual(timed);
    expect(timed).toContain("plank");
    expect(timed).toContain("rowing-machine");
    expect(timed.length).toBeLessThan(catalog.exercises.length / 2);
  });

  it("give the names the app shows", () => {
    expect(exerciseName("bench-press-barbell", "fr")).toBe("Développé couché à la barre");
    expect(exerciseName("bench-press-barbell", "en")).toBe("Barbell Bench Press");
    expect(isTimedExercise("plank")).toBe(true);
    expect(isTimedExercise("bench-press-barbell")).toBe(false);
  });

  it.each(["exercise-from-a-later-version", "", "constructor", "toString", "__proto__", "hasOwnProperty"])(
    "do not know « %s »",
    (id) => {
      expect(exerciseName(id, "fr")).toBeNull();
      expect(exerciseName(id, "en")).toBeNull();
      expect(isTimedExercise(id)).toBe(false);
    },
  );

  it("name every exercise of the six bundled programs", async () => {
    const bundled = fixtures.filter((fixture) => fixture.name.startsWith("The bundled program"));
    expect(bundled).toHaveLength(6);
    const unnamed: string[] = [];
    let timed = 0;
    for (const fixture of bundled) {
      const outcome = await readShareLink(fixture.fragment, fixture.fragment.length);
      if (outcome.kind !== "program") throw new Error(`${fixture.name} is ${outcome.kind}.`);
      for (const day of outcome.program.days) {
        if (day.kind !== "strength") continue;
        for (const { source } of day.exercises) {
          if (source.kind !== "catalog" || exerciseName(source.id, "fr") === null) unnamed.push(JSON.stringify(source));
          else if (isTimedExercise(source.id)) timed += 1;
        }
      }
    }
    expect(unnamed).toEqual([]);
    expect(timed).toBeGreaterThan(0);
  });
});
