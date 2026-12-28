import { readFileSync } from "node:fs";
import { expect, test, type Page } from "@playwright/test";
import { EXAMPLE_FRAGMENT, fragmentFor } from "../src/lib/shared-program/testing";

const ORIGIN = `http://localhost:${process.env.E2E_PORT ?? 3100}`;
const OPEN_IN_APP = "J'ai déjà Pulse : ouvrir le programme";

type Fixture = { name: string; fragment: string; outcome: string };
const FIXTURES: Fixture[] = JSON.parse(
  readFileSync(new URL("../src/lib/shared-program/fixtures.json", import.meta.url), "utf8"),
);
const fixtureNamed = (words: string) => {
  const found = FIXTURES.filter((fixture) => fixture.name.includes(words));
  if (found.length !== 1) throw new Error(`${found.length} fixtures are named « ${words} ».`);
  return found[0];
};
/** The largest program of the fixtures: every limit at its value, 20 days of 30 exercises. */
const LARGEST = fixtureNamed("Every limit at its value");
/** The longest fragment a reader accepts, and the shortest it refuses: the same small program, padded. */
const LONGEST = fixtureNamed("7,999 characters");
const TOO_LONG = fixtureNamed("8,001 characters");

const REST = null;
/** Names of 80 characters without a space, the longest the reader keeps. */
const UNBROKEN_NAMES = fragmentFor({
  n: "a".repeat(80),
  w: [0, REST, REST, REST, REST, REST, REST],
  d: [{ n: "b".repeat(80), x: [[0, 3, 8, 12, 8, 60]] }],
  c: [{ n: "c".repeat(80) }],
});
const LEGS_ONLY = fragmentFor({ n: "Jambes seules", w: [0, REST, REST, REST, REST, REST, REST], d: [{ n: "Jambes", x: [] }] });

const dayHeading = (page: Page, name: string) => page.getByRole("heading", { level: 2, name });

/**
 * What the content of the page sets past the edges of the screen. `main` clips what overflows, so a name too wide
 * would not make the page scroll sideways: it would be cut, which a check of the width of the page does not see.
 */
const pastTheEdges = (page: Page) =>
  page.evaluate(() =>
    [...document.querySelectorAll("main *")]
      .filter((element) => !element.closest('[aria-hidden="true"]'))
      .filter((element) => {
        const { left, right, width } = element.getBoundingClientRect();
        return width > 0 && (left < -0.5 || right > window.innerWidth + 0.5);
      })
      .map((element) => `${element.tagName.toLowerCase()} « ${(element.textContent ?? "").slice(0, 30)} »`),
  );

test.describe("a shared program", () => {
  test("/p shows the program of its link and opens it in the app", async ({ page }) => {
    await page.goto(`/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.getByRole("heading", { level: 1, name: "Un programme partagé avec toi" })).toBeVisible();
    await expect(page.getByText("Haut / Bas", { exact: true })).toBeVisible();
    await expect(page.getByText("4 séances par semaine")).toBeVisible();
    await expect(dayHeading(page, "Lundi, vendredi · Haut")).toBeVisible();
    await expect(page.getByRole("listitem").filter({ hasText: "Développé couché à la barre" })).toContainText("4 × 6–10");
    await expect(dayHeading(page, "Dimanche · Footing")).toBeVisible();
    await expect(page.getByText("Sortie facile · 40 min")).toBeVisible();

    await expect(page.getByRole("link", { name: OPEN_IN_APP })).toHaveAttribute(
      "href",
      `fr.seonay.pulse://program#${EXAMPLE_FRAGMENT}`,
    );
    await expect(page.getByRole("main").getByRole("link", { name: "Télécharger Pulse dans l'App Store" })).toHaveAttribute(
      "href",
      /\?pt=129703446&ct=shared-program&mt=8$/,
    );
    // The audience script sends the title: it never takes the name of the program.
    await expect(page).toHaveTitle("Un programme partagé | Pulse");
  });

  test("/en/p shows it in English", async ({ page }) => {
    await page.goto(`/en/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.locator("html")).toHaveAttribute("lang", "en");
    await expect(page.getByRole("heading", { level: 1, name: "A program shared with you" })).toBeVisible();
    await expect(page.getByText("4 workouts per week")).toBeVisible();
    await expect(dayHeading(page, "Monday, Friday · Haut")).toBeVisible();
    await expect(page.getByRole("listitem").filter({ hasText: "Barbell Bench Press" })).toContainText("4 × 6–10");
    await expect(page.getByRole("link", { name: "I already have Pulse: open the program" })).toHaveAttribute(
      "href",
      `fr.seonay.pulse://program#${EXAMPLE_FRAGMENT}`,
    );
    await expect(page).toHaveTitle("A shared program | Pulse");
  });

  test("the language switch keeps the program, both ways", async ({ page }) => {
    await page.goto(`/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.getByText("4 séances par semaine")).toBeVisible();
    await page.getByRole("contentinfo").getByRole("link", { name: "English" }).click();
    await expect(page).toHaveURL(`${ORIGIN}/en/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.getByText("4 workouts per week")).toBeVisible();
    await page.getByRole("banner").getByRole("link", { name: "Français" }).first().click();
    await expect(page).toHaveURL(`${ORIGIN}/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.getByText("4 séances par semaine")).toBeVisible();
  });

  test("the page reads a second link opened in the same tab, and the first one again on the way back", async ({ page }) => {
    await page.goto(`/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.getByText("Haut / Bas", { exact: true })).toBeVisible();
    await page.evaluate((fragment) => {
      window.location.hash = fragment;
    }, LEGS_ONLY);
    await expect(page.getByText("Jambes seules")).toBeVisible();
    await expect(page.getByText("Haut / Bas", { exact: true })).toHaveCount(0);
    await expect(page.getByRole("link", { name: OPEN_IN_APP })).toHaveAttribute("href", `fr.seonay.pulse://program#${LEGS_ONLY}`);
    await page.goBack();
    await expect(page.getByText("Haut / Bas", { exact: true })).toBeVisible();
    await expect(page.getByText("Jambes seules")).toHaveCount(0);
  });

  test("the longest link is read on both pages, whatever an app adds to the address; a longer one is not", async ({ page }) => {
    expect([LONGEST.fragment.length, TOO_LONG.fragment.length]).toEqual([7999, 8001]);
    for (const address of [`/p?utm_source=newsletter&utm_medium=email#${LONGEST.fragment}`, `/en/p#${LONGEST.fragment}`]) {
      await page.goto(address);
      await expect(page.getByText("Programme long", { exact: true }), address.slice(0, 40)).toBeVisible();
    }
    await page.goto(`/p#${TOO_LONG.fragment}`);
    await expect(page.getByRole("status")).toContainText("Ce lien est incomplet");
  });

  test("the skip link leads to the content and leaves the program in the address", async ({ page }) => {
    await page.goto(`/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.getByText("Haut / Bas", { exact: true })).toBeVisible();
    await page.keyboard.press("Tab");
    await expect(page.getByRole("link", { name: "Aller au contenu" })).toBeFocused();
    await page.keyboard.press("Enter");

    // A plain jump to #contenu would replace the link: the page would say it is incomplete.
    await expect(page).toHaveURL(`${ORIGIN}/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.getByRole("main")).toBeFocused();
    // The focus is on the whole content: no ring is drawn around it.
    expect(await page.getByRole("main").evaluate((main) => getComputedStyle(main).outlineStyle)).toBe("none");
    await expect(page.getByText("Haut / Bas", { exact: true })).toBeVisible();
    await expect(page.getByRole("link", { name: OPEN_IN_APP })).toHaveAttribute(
      "href",
      `fr.seonay.pulse://program#${EXAMPLE_FRAGMENT}`,
    );
    // The keyboard goes on from the content: its first link, not the nav again.
    await page.keyboard.press("Tab");
    await expect(page.getByRole("main").getByRole("link", { name: "Télécharger Pulse dans l'App Store" })).toBeFocused();
  });

  for (const [what, address] of [
    ["without a link", "/p"],
    ["with a link cut short", `/p#${EXAMPLE_FRAGMENT.slice(0, 120)}`],
  ] as const) {
    test(`/p ${what} says the link is incomplete, and keeps the App Store badge`, async ({ page }) => {
      await page.goto(address);
      await expect(page.getByRole("status")).toContainText("Ce lien est incomplet");
      await expect(page.getByRole("main").getByRole("link", { name: "Télécharger Pulse dans l'App Store" })).toBeVisible();
      await expect(page.getByRole("link", { name: OPEN_IN_APP })).toHaveCount(0);
      await expect(page.getByRole("main").getByRole("heading", { level: 2 })).toHaveCount(0);
    });
  }

  test("a link from a later version is said so, and still opens in the app", async ({ page }) => {
    await page.goto("/en/p#v2.x");
    await expect(page.getByRole("status")).toContainText("newer version of Pulse");
    await expect(page.getByRole("link", { name: "I already have Pulse: open the program" })).toHaveAttribute(
      "href",
      "fr.seonay.pulse://program#v2.x",
    );
  });
});

test.describe("what a shared program page sends", () => {
  for (const path of ["/p", "/en/p"]) {
    test(`${path} asks nothing of another site, and no request carries the program`, async ({ page, context }) => {
      const requests: { url: string; body: string }[] = [];
      page.on("request", (request) => requests.push({ url: request.url(), body: request.postData() ?? "" }));

      await page.goto(`${path}#${EXAMPLE_FRAGMENT}`);
      await expect(page.getByText("Haut / Bas", { exact: true })).toBeVisible();
      await page.waitForLoadState("networkidle");
      await page.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight));
      await page.waitForLoadState("networkidle");

      expect(requests.length).toBeGreaterThan(0);
      const foreign = requests.filter(
        ({ url }) => !url.startsWith(`${ORIGIN}/`) && !url.startsWith("data:") && !url.startsWith("blob:"),
      );
      expect(foreign).toEqual([]);
      // What follows « v1. », and its start alone in case something had cut it.
      const data = EXAMPLE_FRAGMENT.slice(3);
      const carrying = requests.filter(({ url, body }) => [data, data.slice(0, 24)].some((part) => url.includes(part) || body.includes(part)));
      expect(carrying).toEqual([]);
      expect(await context.cookies()).toEqual([]);
    });
  }

  test("the served HTML is the same for every link: generic, kept out of search engines, with a share image", async ({
    request,
  }) => {
    for (const [path, title] of [
      ["/p", "Un programme partagé | Pulse"],
      ["/en/p", "A shared program | Pulse"],
    ] as const) {
      const html = await (await request.get(path)).text();
      expect(html, path).toContain(`<title>${title}</title>`);
      expect(html, path).toMatch(/<meta name="robots" content="noindex[^"]*"/);
      // Safari's own banner would open the app without the program.
      expect(html, path).not.toContain("apple-itunes-app");
      // No address of the page is named: Safari shares the canonical one in place of the address bar's, and any
      // address the server can write is the page without its program.
      expect(html, path).not.toMatch(/rel="canonical"/i);
      expect(html, path).not.toMatch(/property="og:url"/i);
      expect(html, path).not.toMatch(/<link[^>]*rel="alternate"[^>]*hreflang/i);
      expect(html, path).toContain("ct=shared-program");
      const image = html.match(/<meta property="og:image" content="([^"]+)"/)?.[1];
      expect(image, path).toBeTruthy();
      const response = await request.get(new URL(image!).pathname);
      expect(response.status(), image).toBe(200);
      expect(response.headers()["content-type"]).toContain("image/png");
    }
    const sitemap = await (await request.get("/sitemap.xml")).text();
    expect(sitemap).not.toMatch(/\/p<\/loc>/);
  });

  test("the associated domain file opens the two pages in the app, and nothing else", async ({ request }) => {
    const response = await request.get("/.well-known/apple-app-site-association", { maxRedirects: 0 });
    expect(response.status()).toBe(200);
    expect(response.headers()["content-type"]).toContain("application/json");
    expect(await response.json()).toEqual({
      applinks: { details: [{ appIDs: ["UP9NVJDBKA.fr.seonay.pulse"], components: [{ "/": "/p" }, { "/": "/en/p" }] }] },
    });
  });
});

test.describe("a shared program at 360 px", () => {
  test.use({ viewport: { width: 360, height: 740 } });

  for (const [what, fragment, shown] of [
    ["the largest program of the fixtures", LARGEST.fragment, /par semaine/],
    ["names of 80 characters without a space", UNBROKEN_NAMES, "1 séance par semaine"],
  ] as const) {
    test(`nothing is cut and nothing scrolls sideways with ${what}`, async ({ page }) => {
      await page.goto(`/p#${fragment}`);
      await expect(page.getByText(shown).first()).toBeVisible();
      await expect(page.getByRole("main").getByRole("heading", { level: 2 }).first()).toBeVisible();
      expect(await pastTheEdges(page)).toEqual([]);

      const height = await page.evaluate(() => document.documentElement.scrollHeight);
      for (const fraction of [0, 0.5, 1]) {
        await page.evaluate(({ y }) => window.scrollTo(0, y), { y: Math.max(0, (height - 740) * fraction) });
        await page.waitForTimeout(150);
        expect(await page.evaluate(() => document.documentElement.scrollWidth), `at ${fraction * 100}%`).toBeLessThanOrEqual(360);
      }
    });
  }

  test("the App Store badge and the link to the app are on the first screen", async ({ page }) => {
    await page.goto(`/p#${EXAMPLE_FRAGMENT}`);
    await expect(page.getByRole("main").getByRole("link", { name: "Télécharger Pulse dans l'App Store" })).toBeInViewport();
    await expect(page.getByRole("link", { name: OPEN_IN_APP })).toBeInViewport();
  });
});
