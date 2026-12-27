// @vitest-environment node
import { describe, expect, it } from "vitest";
import appLinks from "./app-links.json";
import { exerciseName } from "./exercises";
import type { SharedExercise, SharedProgram } from "./program";
import { readShareLink } from "./read";
import { type Facts, factsOf } from "./testing";

/**
 * Links written by the app's own encoder: `fixtures.json` is written by Node, these are what an iPhone shares. The
 * file is written by the suite `AppMadeLinksTests` of Packages/PulseFeatures, which also checks that it still holds
 * what the app writes today (AGENTS.md, « Known traps », says how to write it again).
 */
type AppLink = { name: string; fragment: string; outcome: string; program: Facts };

const APP_LINKS: AppLink[] = appLinks;

async function programOf(fragment: string): Promise<SharedProgram> {
  const outcome = await readShareLink(fragment);
  if (outcome.kind !== "program") throw new Error(`A program was expected, the link is ${outcome.kind}.`);
  return outcome.program;
}

/** A row of a routine as the page reads it: without a superset and with one range for every set, unless `more` says so. */
function row(
  source: SharedExercise["source"],
  sets: number,
  [repsMin, repsMax]: [number, number],
  targetRPE: number,
  restSeconds: number,
  more: Partial<SharedExercise> = {},
): SharedExercise {
  return { source, sets, repsMin, repsMax, targetRPE, restSeconds, supersetGroup: null, perSet: false, ...more };
}

const catalog = (id: string): SharedExercise["source"] => ({ kind: "catalog", id });
const HOLD: SharedExercise["source"] = { kind: "custom", name: "Gainage sur ballon", timed: true };
const PULL: SharedExercise["source"] = { kind: "custom", name: "Tirage maison", timed: false };

/**
 * « Maison », the program `SharedProgramSamples.homeProgram` builds in the tests of Packages/PulseFeatures, with what
 * the bundled programs do not hold. It is written here by hand, from that program and not from its link: a key the two
 * sides would not read alike shows in this comparison.
 */
const HOME: SharedProgram = {
  name: "Maison",
  week: [0, null, 1, null, 0, null, 2],
  days: [
    {
      kind: "strength",
      name: "Circuit",
      exercises: [
        row(HOLD, 3, [30, 60], 7, 0, { supersetGroup: 1 }),
        row(catalog("plank"), 3, [30, 60], 7, 60, { supersetGroup: 1 }),
        // 10 to 12, then 8 to 10, then 6 to 8: the two bounds cover the three sets.
        row(PULL, 3, [6, 12], 8.5, 120, { perSet: true }),
        row(catalog("push-up"), 4, [8, 12], 8, 90),
        row(HOLD, 1, [45, 45], 6, 0),
      ],
    },
    {
      kind: "run",
      name: "Fractionné",
      run: {
        type: "intervals",
        minutes: null,
        kilometers: null,
        intervals: { warmupMinutes: 10, repetitions: 6, effort: { meters: 400 }, recoverySeconds: 90, cooldownMinutes: 5 },
      },
    },
    { kind: "run", name: "Sortie longue", run: { type: "long", minutes: null, kilometers: 12, intervals: null } },
    { kind: "strength", name: "Rappel", exercises: [row(catalog("pull-up"), 5, [3, 5], 9, 180)] },
  ],
};

describe("the links made by the app (app-links.json)", () => {
  it("hold the six programs bundled with the app, and a program with what they do not hold", () => {
    expect(APP_LINKS.length).toBeGreaterThanOrEqual(7);
    expect(APP_LINKS.filter((link) => link.name.startsWith("The bundled program"))).toHaveLength(6);
    expect(new Set(APP_LINKS.map((link) => link.name)).size).toBe(APP_LINKS.length);
  });

  it.each(APP_LINKS)("$name", async ({ fragment, outcome, program }) => {
    expect(outcome).toBe("program");
    expect(factsOf(await programOf(fragment))).toEqual(program);
  });

  it("read « Maison » as the app's tests build it: custom exercises, a superset, ranges per set and runs", async () => {
    const home = APP_LINKS.find((link) => link.name.includes("« Maison »"));
    expect(await programOf(home?.fragment ?? "")).toEqual(HOME);
  });

  it("name every exercise the app takes from its catalog", async () => {
    const unnamed: string[] = [];
    let named = 0;
    for (const link of APP_LINKS) {
      for (const day of (await programOf(link.fragment)).days) {
        if (day.kind !== "strength") continue;
        for (const { source } of day.exercises) {
          if (source.kind !== "catalog") continue;
          if (exerciseName(source.id, "fr") === null || exerciseName(source.id, "en") === null) unnamed.push(source.id);
          else named += 1;
        }
      }
    }
    expect(unnamed).toEqual([]);
    expect(named).toBeGreaterThan(50);
  });
});
