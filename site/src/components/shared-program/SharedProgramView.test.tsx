import { cleanup, render, screen, within } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { APP_STORE_LIVE } from "@/lib/config";
import type { Locale } from "@/lib/i18n";
import { parseSharedProgram, type SharedProgram } from "@/lib/shared-program/program";
import type { ShareLinkOutcome } from "@/lib/shared-program/read";
import { EXAMPLE_FRAGMENT, EXAMPLE_PAYLOAD } from "@/lib/shared-program/testing";
import { SharedProgramView } from "./SharedProgramView";

const REST = null;

function programOf(content: unknown): SharedProgram {
  const program = parseSharedProgram(content);
  if (!program) throw new Error("The content was expected to be a program.");
  return program;
}

/** A program of one strength day made of `rows`, trained on Monday. */
const oneDay = (rows: unknown[], overrides: Record<string, unknown> = {}) =>
  programOf({ n: "Programme", w: [0, REST, REST, REST, REST, REST, REST], d: [{ n: "Jour", x: rows }], ...overrides });

type Outcome = ShareLinkOutcome | { kind: "loading" };

function show(outcome: Outcome, locale: Locale = "fr", fragment = EXAMPLE_FRAGMENT) {
  return render(<SharedProgramView locale={locale} fragment={fragment} outcome={outcome} />);
}

const showProgram = (program: SharedProgram, locale: Locale = "fr") => show({ kind: "program", program }, locale);

/** The row of an exercise: its name, its superset marker and its volume. */
const rowOf = (name: string) => {
  const row = screen.getByText(name).closest("li");
  if (!row) throw new Error(`« ${name} » is not in a row.`);
  return row;
};

/** The section of a day, found by its heading. */
const dayOf = (heading: string) => {
  const section = screen.getByRole("heading", { level: 2, name: heading }).closest("section");
  if (!section) throw new Error(`« ${heading} » is not in a section.`);
  return within(section);
};

const WORDS = {
  fr: {
    heading: "Un programme partagé avec toi",
    badge: "Télécharger Pulse dans l'App Store",
    afterInstall: "Après l'installation, touche à nouveau le lien reçu pour ajouter ce programme.",
    openInApp: "J'ai déjà Pulse : ouvrir le programme",
    nothingOpens: "Rien ne s'ouvre ? Mets Pulse à jour.",
    inTheLink: "Ce programme est écrit dans le lien lui-même. Pulse ne le reçoit pas et ne le garde nulle part.",
    newer: /version plus récente de Pulse/,
    unreadable: /Ce lien est incomplet/,
    unsupported: /Ouvre ce lien sur ton iPhone\./,
  },
  en: {
    heading: "A program shared with you",
    badge: "Download Pulse on the App Store",
    afterInstall: "After installing, tap the link you received again to add this program.",
    openInApp: "I already have Pulse: open the program",
    nothingOpens: "Nothing opens? Update Pulse.",
    inTheLink: "This program is written in the link itself. Pulse does not receive it and does not keep it anywhere.",
    newer: /newer version of Pulse/,
    unreadable: /This link is incomplete/,
    unsupported: /Open this link on your iPhone\./,
  },
} as const;

const example = programOf(EXAMPLE_PAYLOAD);

afterEach(cleanup);

describe("a shared program", () => {
  it("shows what the link carries, in French", () => {
    showProgram(example);
    expect(screen.getByRole("heading", { level: 1, name: WORDS.fr.heading })).toBeInTheDocument();
    expect(screen.getByText("Haut / Bas")).toBeInTheDocument();
    expect(screen.getByText("4 séances par semaine")).toBeInTheDocument();

    const upper = dayOf("Lundi, vendredi · Haut");
    expect(within(rowOf("Développé couché à la barre")).getByText("4 × 6–10")).toBeInTheDocument();
    expect(within(rowOf("Tirage maison")).getByText("3 × 10–15")).toBeInTheDocument();
    expect(upper.getAllByRole("listitem")).toHaveLength(2);

    const lower = dayOf("Mercredi · Bas");
    expect(within(rowOf("Pompes")).getByText("Par série · 8–12")).toBeInTheDocument();
    expect(lower.getAllByRole("listitem")).toHaveLength(1);

    expect(dayOf("Dimanche · Footing").getByText("Sortie facile · 40 min")).toBeInTheDocument();
    expect(screen.getByText(WORDS.fr.inTheLink)).toBeInTheDocument();
  });

  it("shows the same program in English", () => {
    showProgram(example, "en");
    expect(screen.getByRole("heading", { level: 1, name: WORDS.en.heading })).toBeInTheDocument();
    expect(screen.getByText("Haut / Bas")).toBeInTheDocument();
    expect(screen.getByText("4 workouts per week")).toBeInTheDocument();
    dayOf("Monday, Friday · Haut");
    expect(within(rowOf("Barbell Bench Press")).getByText("4 × 6–10")).toBeInTheDocument();
    expect(within(rowOf("Tirage maison")).getByText("3 × 10–15")).toBeInTheDocument();
    expect(within(rowOf("Push-up")).getByText("Per set · 8–12")).toBeInTheDocument();
    expect(dayOf("Sunday · Footing").getByText("Easy run · 40 min")).toBeInTheDocument();
    expect(screen.getByText(WORDS.en.inTheLink)).toBeInTheDocument();
  });

  it("lists the days in the order of the week", () => {
    showProgram(example);
    expect(screen.getAllByRole("heading", { level: 2 }).map((heading) => heading.textContent?.replace(/\s+/g, " ").trim())).toEqual([
      "Lundi, vendredi · Haut",
      "Mercredi · Bas",
      "Dimanche · Footing",
    ]);
  });

  it("draws the week, with its training days", () => {
    const { container } = showProgram(example);
    const week = [...container.querySelectorAll("[data-weekday]")];
    expect(week).toHaveLength(7);
    expect(week.map((day) => day.getAttribute("data-training"))).toEqual([
      "true",
      "false",
      "true",
      "false",
      "true",
      "false",
      "true",
    ]);
  });

  it.each(["fr", "en"] as const)("opens the program in the app from its own link (%s)", (locale) => {
    showProgram(example, locale);
    const link = screen.getByRole("link", { name: WORDS[locale].openInApp });
    expect(link).toHaveAttribute("href", `fr.seonay.pulse://program#${EXAMPLE_FRAGMENT}`);
    expect(screen.getByText(WORDS[locale].nothingOpens)).toBeInTheDocument();
  });

  it("counts nothing when the program is opened in the app", () => {
    showProgram(example);
    const link = screen.getByRole("link", { name: WORDS.fr.openInApp });
    // The audience script holds back a click it counts and navigates later: this link must stay a plain link.
    expect(link.getAttributeNames().filter((name) => name.startsWith("data-umami"))).toEqual([]);
  });

  it.runIf(APP_STORE_LIVE).each(["fr", "en"] as const)("counts its downloads in a campaign of their own (%s)", (locale) => {
    showProgram(example, locale);
    const badge = screen.getByRole("link", { name: WORDS[locale].badge });
    expect(badge.getAttribute("href")).toContain("?pt=129703446&ct=shared-program&mt=8");
    expect(badge).toHaveAttribute("data-umami-event-placement", "shared-program");
    expect(screen.getByText(WORDS[locale].afterInstall)).toBeInTheDocument();
  });

  it("gives a name to a program and to a day that have none", () => {
    showProgram(programOf({ n: " ", w: [0, REST, REST, REST, REST, REST, REST], d: [{ x: [] }] }));
    expect(screen.getByText("Programme reçu")).toBeInTheDocument();
    dayOf("Lundi · Séance");
  });

  it("gives them a name in English too", () => {
    showProgram(programOf({ w: [0, REST, REST, REST, REST, REST, REST], d: [{ n: "", x: [] }] }), "en");
    expect(screen.getByText("Received program")).toBeInTheDocument();
    dayOf("Monday · Workout");
  });

  it("says one session per week in the singular", () => {
    showProgram(oneDay([]));
    expect(screen.getByText("1 séance par semaine")).toBeInTheDocument();
  });

  it("names an exercise it does not know « Autre exercice », and keeps its numbers", () => {
    showProgram(
      oneDay([
        ["exercise-from-a-later-version", 5, 3, 5, 9, 180],
        [4, 2, 12, 15, 8, 60],
        ["constructor", 1, 20, 20, 7, 30],
      ]),
    );
    const rows = dayOf("Lundi · Jour").getAllByRole("listitem");
    expect(rows.map((row) => row.textContent)).toEqual([
      expect.stringMatching(/^Autre exercice\s*5 × 3–5$/),
      expect.stringMatching(/^Autre exercice\s*2 × 12–15$/),
      expect.stringMatching(/^Autre exercice\s*1 × 20$/),
    ]);
  });

  it("names it « Other exercise » in English", () => {
    showProgram(oneDay([["exercise-from-a-later-version", 5, 3, 5, 9, 180]]), "en");
    expect(within(rowOf("Other exercise")).getByText("5 × 3–5")).toBeInTheDocument();
  });

  it("prints seconds for an exercise counted in time, from the catalog or from the link", () => {
    showProgram(
      oneDay(
        [
          ["plank", 3, 30, 60, 8, 60],
          [0, 2, 45, 45, 8, 60],
          ["rowing-machine", 1, 600, 1200, 7, 0],
          [1, 3, 30, 60, 8, 60],
        ],
        { c: [{ n: "Chaise", td: true }, { n: "Fentes" }] },
      ),
    );
    expect(within(rowOf("Planche")).getByText("3 × 30–60 s")).toBeInTheDocument();
    expect(within(rowOf("Chaise")).getByText("2 × 45 s")).toBeInTheDocument();
    expect(within(rowOf("Rameur")).getByText("1 × 10–20 min")).toBeInTheDocument();
    expect(within(rowOf("Fentes")).getByText("3 × 30–60")).toBeInTheDocument();
  });

  it("marks the exercises of a superset", () => {
    showProgram(
      oneDay([
        ["push-up", 3, 8, 12, 8, 60, 1],
        ["plank", 3, 30, 60, 8, 60, 1],
        ["back-squat-barbell", 3, 5, 8, 8, 180],
        ["bench-press-barbell", 3, 5, 8, 8, 180, 2],
        ["barbell-row", 3, 5, 8, 8, 180, 2],
      ]),
    );
    expect(within(rowOf("Pompes")).getByText("A1")).toBeInTheDocument();
    expect(within(rowOf("Planche")).getByText("A2")).toBeInTheDocument();
    expect(within(rowOf("Squat barre")).queryByText(/^[A-Z]\d$/)).toBeNull();
    expect(within(rowOf("Développé couché à la barre")).getByText("B1")).toBeInTheDocument();
    expect(within(rowOf("Rowing à la barre")).getByText("B2")).toBeInTheDocument();
  });

  it("shows a run with guided intervals", () => {
    showProgram(
      programOf({
        n: "Course",
        w: [0, REST, REST, REST, REST, REST, REST],
        d: [{ n: "Fractionné", r: { y: "intervals", i: { wu: 10, n: 6, em: 400, rec: 90, cd: 10 } } }],
      }),
    );
    expect(dayOf("Lundi · Fractionné").getByText("10 min + 6 × 400 m, récup 1 min 30 + 10 min")).toBeInTheDocument();
  });

  it("says a strength day without exercises is empty rather than showing nothing", () => {
    showProgram(oneDay([]));
    expect(dayOf("Lundi · Jour").queryAllByRole("listitem")).toHaveLength(0);
    expect(dayOf("Lundi · Jour").getByText("Aucun exercice")).toBeInTheDocument();
  });

  it("lists the days of a week with no training day, without counting sessions", () => {
    showProgram(programOf({ n: "À la carte", w: [REST, REST, REST, REST, REST, REST, REST], d: [{ n: "A", x: [] }, { n: "B", x: [] }] }));
    expect(screen.getByText("À la carte")).toBeInTheDocument();
    expect(screen.queryByText(/par semaine/)).toBeNull();
    dayOf("Hors semaine type · A");
    dayOf("Hors semaine type · B");
  });

  it("lists a day that no weekday schedules after the others", () => {
    showProgram(
      programOf({ n: "Deux jours", w: [REST, REST, 1, REST, REST, REST, REST], d: [{ n: "En plus", x: [] }, { n: "Planifié", x: [] }] }),
      "en",
    );
    expect(screen.getAllByRole("heading", { level: 2 }).map((heading) => heading.textContent?.replace(/\s+/g, " ").trim())).toEqual([
      "Wednesday · Planifié",
      "Not in the weekly plan · En plus",
    ]);
  });

  it("prints the names of the link as text, never as markup", () => {
    const markup = '<img src=x onerror=alert(1)><b>gras</b>';
    const { container } = showProgram(
      programOf({ n: markup, w: [0, REST, REST, REST, REST, REST, REST], d: [{ n: markup, x: [[0, 3, 8, 12, 8, 60]] }], c: [{ n: markup }] }),
    );
    expect(screen.getAllByText(markup)).toHaveLength(3);
    expect(container.querySelector("img[src='x']")).toBeNull();
    expect(container.querySelector("b")).toBeNull();
  });

  it("keeps a long name without spaces inside the page", () => {
    showProgram(oneDay([[0, 3, 8, 12, 8, 60]], { n: "a".repeat(80), c: [{ n: "b".repeat(80) }] }));
    for (const name of ["a".repeat(80), "b".repeat(80)]) {
      expect(screen.getByText(name).className).toMatch(/\[overflow-wrap:anywhere\]/);
    }
  });
});

describe.each(["fr", "en"] as const)("a link that is not a program (%s)", (locale) => {
  const words = WORDS[locale];
  const nothingOfAProgram = () => {
    expect(screen.queryAllByRole("heading", { level: 2 })).toHaveLength(0);
    expect(screen.queryByText(words.inTheLink)).toBeNull();
    expect(document.querySelector("[data-weekday]")).toBeNull();
  };

  it("shows the heading alone while the link is being read", () => {
    show({ kind: "loading" }, locale);
    expect(screen.getByRole("heading", { level: 1, name: words.heading })).toBeInTheDocument();
    expect(screen.getByText(words.afterInstall)).toBeInTheDocument();
    expect(screen.queryByRole("link", { name: words.openInApp })).toBeNull();
    for (const message of [words.newer, words.unreadable, words.unsupported]) expect(screen.queryByText(message)).toBeNull();
    nothingOfAProgram();
  });

  it("says a link is incomplete, and does not offer to open it in the app", () => {
    show({ kind: "unreadable" }, locale, EXAMPLE_FRAGMENT.slice(0, 40));
    expect(screen.getByText(words.unreadable)).toBeInTheDocument();
    expect(screen.queryByRole("link", { name: words.openInApp })).toBeNull();
    expect(screen.queryByText(words.nothingOpens)).toBeNull();
    nothingOfAProgram();
  });

  it("does not say that tapping an incomplete link again adds the program", () => {
    show({ kind: "unreadable" }, locale, EXAMPLE_FRAGMENT.slice(0, 40));
    expect(screen.queryByText(words.afterInstall)).toBeNull();
  });

  it.each([{ kind: "loading" }, { kind: "newer" }, { kind: "unsupported" }] as const)(
    "says to tap the link again after installing when the link is $kind",
    (outcome) => {
      show(outcome, locale);
      expect(screen.getByText(words.afterInstall)).toBeInTheDocument();
    },
  );

  it("says the same of an address without a link", () => {
    show({ kind: "unreadable" }, locale, "");
    expect(screen.getByText(words.unreadable)).toBeInTheDocument();
    expect(screen.queryByRole("link", { name: words.openInApp })).toBeNull();
  });

  it("says a link comes from a newer version, and still opens it in the app", () => {
    show({ kind: "newer" }, locale, "v2.x");
    expect(screen.getByText(words.newer)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: words.openInApp })).toHaveAttribute("href", "fr.seonay.pulse://program#v2.x");
    nothingOfAProgram();
  });

  it("says to open the link on an iPhone when the browser cannot read it, and still opens it in the app", () => {
    show({ kind: "unsupported" }, locale);
    expect(screen.getByText(words.unsupported)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: words.openInApp })).toHaveAttribute(
      "href",
      `fr.seonay.pulse://program#${EXAMPLE_FRAGMENT}`,
    );
    nothingOfAProgram();
  });

  it.runIf(APP_STORE_LIVE).each([{ kind: "loading" }, { kind: "unreadable" }, { kind: "newer" }, { kind: "unsupported" }] as const)(
    "keeps the App Store badge when the link is $kind",
    (outcome) => {
      show(outcome, locale);
      expect(screen.getByRole("link", { name: words.badge }).getAttribute("href")).toContain("&ct=shared-program&");
    },
  );

  it("tells a screen reader what was found", () => {
    show({ kind: "unreadable" }, locale);
    expect(screen.getByRole("status")).toHaveTextContent(words.unreadable);
  });
});
