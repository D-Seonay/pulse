import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { listEnglishScreens } from "./english-screens";
import { allScreensInEnglish, capture, ENGLISH_SCREENS, parseScreenList, SCREEN_NAMES, shownInFrench } from "./screens";

const PUBLIC = path.resolve(import.meta.dirname, "../../public");

describe("the captures of the app", () => {
  it("all exist in French, in public/screens/", () => {
    for (const name of SCREEN_NAMES) expect(fs.existsSync(path.join(PUBLIC, "screens", `${name}.jpg`)), name).toBe(true);
  });

  it("only carry, in public/screens/en/, files named after a French capture", () => {
    const folder = path.join(PUBLIC, "screens", "en");
    const files = fs.existsSync(folder) ? fs.readdirSync(folder).filter((file) => !file.startsWith(".")) : [];
    for (const file of files) expect(SCREEN_NAMES.map((name) => `${name}.jpg`), file).toContain(file);
  });

  it("are listed in English from the files present at build time", () => {
    const publicDir = fs.mkdtempSync(path.join(os.tmpdir(), "pulse-screens-"));
    try {
      expect(listEnglishScreens(publicDir)).toEqual([]);
      fs.mkdirSync(path.join(publicDir, "screens", "en"), { recursive: true });
      fs.writeFileSync(path.join(publicDir, "screens", "en", "stats.jpg"), "");
      fs.writeFileSync(path.join(publicDir, "screens", "en", "today.jpg"), "");
      fs.writeFileSync(path.join(publicDir, "screens", "en", "notes.txt"), "");
      expect(listEnglishScreens(publicDir)).toEqual(["today", "stats"]);
    } finally {
      fs.rmSync(publicDir, { recursive: true, force: true });
    }
  });

  it("read the build's list, and ignore what is not a known capture", () => {
    expect(parseScreenList(undefined)).toEqual([]);
    expect(parseScreenList("")).toEqual([]);
    expect(parseScreenList("stats, today,nope")).toEqual(["today", "stats"]);
    // Sans PULSE_EN_SCREENS (les tests), aucune capture anglaise.
    expect(ENGLISH_SCREENS).toEqual([]);
  });

  it("fall back to the French capture on the English page, and say so in the description", () => {
    expect(capture("today", "en", "Pulse's Today screen: a score of 58.", [])).toEqual({
      src: "/screens/today.jpg",
      alt: "Pulse's Today screen, shown in French: a score of 58.",
    });
    expect(capture("today", "en", "Pulse's Today screen: a score of 58.", ["today"])).toEqual({
      src: "/screens/en/today.jpg",
      alt: "Pulse's Today screen: a score of 58.",
    });
    expect(capture("today", "fr", "L'écran Aujourd'hui : 58.", ["today"])).toEqual({
      src: "/screens/today.jpg",
      alt: "L'écran Aujourd'hui : 58.",
    });
    expect(shownInFrench("The profile.")).toBe("The profile. Shown in French.");
  });

  it("are all in English only once the five exist", () => {
    expect(allScreensInEnglish([])).toBe(false);
    expect(allScreensInEnglish(["today", "stats"])).toBe(false);
    expect(allScreensInEnglish([...SCREEN_NAMES])).toBe(true);
  });
});
