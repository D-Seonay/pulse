import { expect, test, type Page } from "@playwright/test";
import { FEATURES } from "../src/components/sections/features-data";
import { FAQ } from "../src/components/sections/faq-data";
import { GUIDE_SLUGS } from "../src/guides/slugs";

const ORIGIN = `http://localhost:${process.env.E2E_PORT ?? 3100}`;
const DISCLAIMER = "Pulse n'est pas un dispositif médical";

async function scrollToBottom(page: Page) {
  await page.evaluate(async () => {
    const step = Math.max(window.innerHeight / 2, 200);
    for (let y = 0; y < document.documentElement.scrollHeight; y += step) {
      window.scrollTo(0, y);
      await new Promise((resolve) => setTimeout(resolve, 60));
    }
    window.scrollTo(0, document.documentElement.scrollHeight);
  });
}

test.describe("privacy", () => {
  // Umami loads on the Vercel production build only (analyticsEnabled): local builds stay first-party.
  for (const path of ["/", "/en", "/mentions-legales", "/en/legal", "/guides", "/guides/sommeil-et-musculation", "/en/guides", "/en/guides/apple-watch-hrv"]) {
    test(`no third-party requests on ${path}`, async ({ page }) => {
      const urls: string[] = [];
      page.on("request", (request) => urls.push(request.url()));

      await page.goto(path);
      await page.waitForLoadState("networkidle");
      await scrollToBottom(page);
      await page.waitForLoadState("networkidle");

      expect(urls.length).toBeGreaterThan(0);
      const foreign = urls.filter(
        (url) => !url.startsWith(`${ORIGIN}/`) && !url.startsWith("data:") && !url.startsWith("blob:"),
      );
      expect(foreign).toEqual([]);
    });
  }

  test("sets no cookie", async ({ page, context }) => {
    await page.goto("/");
    await page.waitForLoadState("networkidle");
    expect(await context.cookies()).toEqual([]);
  });
});

test.describe("reduced motion", () => {
  test.use({ reducedMotion: "reduce" });

  test("hero is developed at first paint, with no wait and no scroll", async ({ page }) => {
    await page.goto("/");

    const h1 = page.getByRole("heading", { level: 1 });
    // The App Store badge: a link once the app is live, otherwise its "coming soon" caption.
    const badge = page.locator("#top").getByText(/Bientôt sur l'App Store/).or(
      page.locator("#top").getByRole("link", { name: /App Store/ }),
    ).first();
    const firstScreen = page.getByRole("img", { name: /Aujourd'hui de Pulse/ }).first();

    const pill = page.getByText(/(Bientôt|Disponible) sur iPhone/);

    await expect(h1).toBeInViewport({ timeout: 500 });
    for (const target of [h1, pill, badge, firstScreen]) await expect(target).toBeVisible({ timeout: 500 });

    // `toBeVisible` ignores opacity: read the computed opacity of each element,
    // of every ancestor that could hide it, and of what is inside it.
    for (const [name, target] of Object.entries({ h1, pill, badge, firstScreen })) {
      const opacities = await target.evaluate((node) => {
        const chain: number[] = [];
        for (let el: Element | null = node; el; el = el.parentElement) {
          chain.push(Number(getComputedStyle(el).opacity));
        }
        for (const child of node.querySelectorAll("*")) chain.push(Number(getComputedStyle(child).opacity));
        return chain;
      });
      expect(opacities.length, name).toBeGreaterThan(1);
      expect(opacities.filter((opacity) => opacity !== 1), `${name}: opacities in its chain`).toEqual([]);
    }
  });

  test("the hero screen and the badge have no running animation", async ({ page }) => {
    await page.goto("/");
    const running = await page.evaluate(() =>
      document
        .getAnimations()
        .filter((animation) => animation.playState === "running" && animation.effect?.getTiming().iterations !== Infinity)
        .map((animation) => animation.id || (animation as CSSAnimation).animationName || "?"),
    );
    expect(running).toEqual([]);
  });
});

test.describe("no JavaScript", () => {
  test.use({ javaScriptEnabled: false });

  test("the served HTML carries the content", async ({ page }) => {
    await page.goto("/");

    await expect(page.getByRole("heading", { level: 1 })).toContainText("Ta nuit décide de ta séance.");
    for (const feature of FEATURES) {
      await expect(page.getByRole("heading", { name: feature.title })).toHaveCount(1);
    }
    for (const item of FAQ) {
      await expect(page.getByText(item.question, { exact: true })).toHaveCount(1);
    }
    await expect(page.getByText(DISCLAIMER).first()).toBeAttached();
    await expect(
      page.getByText(/Bientôt sur l'App Store/).or(page.getByRole("link", { name: /App Store/ })).first(),
    ).toBeAttached();
  });

  test("the raw HTML has the h1 and the FAQ answers", async ({ request }) => {
    const html = await (await request.get("/")).text();
    expect(html).toContain("Ta nuit décide");
    expect(html).toContain(DISCLAIMER);
    expect(html).toContain(FAQ[0].question.replace(/'/g, "&#x27;"));
  });
});

test.describe("360 px", () => {
  test.use({ viewport: { width: 360, height: 740 } });

  for (const path of ["/", "/en", "/mentions-legales", "/en/legal", "/guides", "/guides/sommeil-et-musculation", "/en/guides", "/en/guides/apple-watch-hrv"]) {
    test(`no horizontal scroll on ${path}`, async ({ page }) => {
      await page.goto(path);
      await page.waitForLoadState("networkidle");

      const width = () => page.evaluate(() => document.documentElement.scrollWidth);
      const height = await page.evaluate(() => document.documentElement.scrollHeight);

      for (const fraction of [0, 0.5, 1]) {
        await page.evaluate(
          ({ y }) => window.scrollTo(0, y),
          { y: Math.max(0, (height - 740) * fraction) },
        );
        await page.waitForTimeout(150);
        expect(await width(), `at ${fraction * 100}% of ${path}`).toBeLessThanOrEqual(360);
      }
    });
  }

  test("no horizontal scroll with reduced motion either", async ({ browser }) => {
    const context = await browser.newContext({ viewport: { width: 360, height: 740 }, reducedMotion: "reduce" });
    const page = await context.newPage();
    await page.goto("/");
    await page.waitForLoadState("networkidle");
    await scrollToBottom(page);
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(360);
    await context.close();
  });
});

test("structure: one h1, every image described or hidden", async ({ page }) => {
  await page.goto("/");
  await page.waitForLoadState("networkidle");
  await scrollToBottom(page);

  await expect(page.locator("h1")).toHaveCount(1);

  const bad = await page.evaluate(() =>
    [...document.querySelectorAll("img")]
      .filter((img) => {
        const alt = img.getAttribute("alt");
        const hidden = img.getAttribute("aria-hidden") === "true" || img.closest("[aria-hidden='true']") !== null;
        return !hidden && (alt === null || alt.trim() === "");
      })
      .map((img) => img.outerHTML.slice(0, 120)),
  );
  expect(bad).toEqual([]);
});

test("simulator: the Sommeil slider changes the score from the keyboard", async ({ page }) => {
  await page.goto("/");
  await page.locator("#score").scrollIntoViewIfNeeded();

  const score = page.getByTestId("score-value");
  const sleep = page.getByRole("slider", { name: "Sommeil" });
  await expect(sleep).toBeVisible();
  await expect(score).toHaveText(/^\d+$/);

  const read = async () => Number(await score.textContent());

  const initial = await read();

  await sleep.focus();
  await page.keyboard.press("Home");
  // The dial follows with spring inertia: poll until it has moved.
  await expect.poll(read, { timeout: 10_000 }).toBeLessThan(initial);
  await expect(sleep).toHaveValue("3");
  const low = await read();

  for (let i = 0; i < 20; i += 1) await page.keyboard.press("ArrowRight");
  await expect.poll(read, { timeout: 10_000 }).toBeGreaterThan(low);
});

test("mobile menu: on a short landscape screen the panel scrolls, so its badge stays reachable", async ({ page }) => {
  await page.setViewportSize({ width: 740, height: 340 });
  await page.goto("/");
  await page.getByRole("button", { name: "Menu" }).click();
  const panel = page.locator("header div[id][class*='max-h']");
  await expect(panel).toBeVisible();
  const box = (await panel.boundingBox())!;
  expect(box.y + box.height).toBeLessThanOrEqual(340);
  await panel.evaluate((element) => element.scrollTo(0, element.scrollHeight));
  const last = (await panel.locator("img").last().boundingBox())!;
  expect(last.y + last.height).toBeLessThanOrEqual(340);
});

test("performance: Chrome reports a largest contentful paint on the home page", async ({ page }) => {
  // An element first painted at opacity 0 never counts as an LCP candidate. If
  // the hero reveal starts from 0 again, Lighthouse has no LCP and scores 0.
  await page.addInitScript(() => {
    const w = window as unknown as { __lcp: number[] };
    w.__lcp = [];
    new PerformanceObserver((list) => {
      for (const entry of list.getEntries()) w.__lcp.push(entry.startTime);
    }).observe({ type: "largest-contentful-paint", buffered: true });
  });
  await page.goto("/");
  await page.waitForLoadState("networkidle");
  await expect
    .poll(() => page.evaluate(() => (window as unknown as { __lcp: number[] }).__lcp.length))
    .toBeGreaterThan(0);
  const lcp = await page.evaluate(() => (window as unknown as { __lcp: number[] }).__lcp.at(-1) ?? Infinity);
  expect(lcp).toBeLessThan(1500);
});

test.describe("English version", () => {
  test("the raw HTML of /en is an English document that cites both versions", async ({ request }) => {
    const html = await (await request.get("/en")).text();
    expect(html).toMatch(/<html[^>]* lang="en"/);
    expect(html).toContain("Your night decides");
    expect(html).toMatch(/<link rel="canonical" href="[^"]*\/en"/);
    expect(html).toMatch(/<link rel="alternate" hrefLang="fr" href="[^"]*"/i);
    expect(html).toMatch(/<link rel="alternate" hrefLang="en" href="[^"]*\/en"/i);
    expect(html).toMatch(/<link rel="alternate" hrefLang="x-default" href="[^"]*"/i);
    expect(html).toContain("/badges/app-store-en.svg");
    expect(html).not.toContain("/badges/app-store-fr.svg");
  });

  test("the raw HTML of / stays French and cites the English version", async ({ request }) => {
    const html = await (await request.get("/")).text();
    expect(html).toMatch(/<html[^>]* lang="fr"/);
    expect(html).toMatch(/<link rel="alternate" hrefLang="en" href="[^"]*\/en"/i);
    expect(html).toContain("/badges/app-store-fr.svg");
    expect(html).not.toContain("uniquement en français");
  });

  test("the badge of /en opens the listing in English, and the nav leads back to French", async ({ page }) => {
    await page.goto("/en");
    const badge = page.getByRole("link", { name: "Download Pulse on the App Store" }).first();
    await expect(badge).toHaveAttribute("href", /id6829265826\?l=en-GB&pt=129703446&ct=site-(hero|nav|menu|cta)&mt=8$/);
    await page.getByRole("navigation", { name: "Main navigation" }).getByRole("link", { name: "Français" }).click();
    await expect(page).toHaveURL(/\/$/);
    await expect(page.locator("html")).toHaveAttribute("lang", "fr");
  });

  test("the two legal notices point at each other, and an unknown address answers 404", async ({ request }) => {
    for (const path of ["/mentions-legales", "/en/legal"]) {
      const legal = await (await request.get(path)).text();
      expect(legal).toMatch(/<link rel="alternate" hrefLang="fr" href="[^"]*\/mentions-legales"/i);
      expect(legal).toMatch(/<link rel="alternate" hrefLang="en" href="[^"]*\/en\/legal"/i);
    }
    expect(await (await request.get("/en/legal")).text()).toContain('lang="en"');
    const missing = await request.get("/en/nope");
    expect(missing.status()).toBe(404);
    // La page 404 globale ne connaît pas l'adresse demandée : elle parle les deux langues.
    const page404 = await missing.text();
    expect(page404).toContain("Pas de pouls sur cette page.");
    expect(page404).toMatch(/<section lang="en"[^>]*>[\s\S]*No pulse on this page\./);
  });

  test("the language switch of a legal notice leads to the other legal notice", async ({ page }) => {
    await page.goto("/mentions-legales");
    await page.getByRole("contentinfo").getByRole("link", { name: "English" }).click();
    await expect(page).toHaveURL(/\/en\/legal$/);
    await page.getByRole("contentinfo").getByRole("link", { name: "Français" }).click();
    await expect(page).toHaveURL(/\/mentions-legales$/);
  });

  for (const [path, destination] of [
    ["/confidentialite", "https://d-seonay.github.io/pulse/confidentialite/"],
    ["/support", "https://d-seonay.github.io/pulse/support/"],
    ["/en/privacy", "https://d-seonay.github.io/pulse/confidentialite/en/"],
    ["/en/support", "https://d-seonay.github.io/pulse/support/en/"],
  ]) {
    test(`${path} redirects to its GitHub Pages page`, async ({ request }) => {
      const response = await request.get(path, { maxRedirects: 0 });
      expect(response.status()).toBe(307);
      expect(response.headers().location).toBe(destination);
    });
  }
});

test.describe("guides", () => {
  test("the guides pages and the legal notices carry a share image that answers", async ({ request }) => {
    for (const path of ["/guides", "/en/guides", "/mentions-legales", "/en/legal"]) {
      const html = await (await request.get(path)).text();
      const image = html.match(/<meta property="og:image" content="([^"]+)"/)?.[1];
      expect(image, path).toBeTruthy();
      const response = await request.get(new URL(image!).pathname);
      expect(response.status(), image).toBe(200);
      expect(response.headers()["content-type"]).toContain("image/png");
    }
  });

  test("an unknown guide answers 404, in both languages", async ({ request }) => {
    expect((await request.get("/guides/n-existe-pas")).status()).toBe(404);
    expect((await request.get("/en/guides/does-not-exist")).status()).toBe(404);
    // A French slug under /en is unknown too.
    expect((await request.get("/en/guides/sommeil-et-musculation")).status()).toBe(404);
  });

  test("an English guide switches to its French translation", async ({ page }) => {
    await page.goto("/en/guides/apple-watch-hrv");
    await expect(page.locator("html")).toHaveAttribute("lang", "en");
    await page.getByRole("contentinfo").getByRole("link", { name: "Français" }).click();
    await expect(page).toHaveURL(/\/guides\/vfc-variabilite-cardiaque$/);
    await expect(page.locator("html")).toHaveAttribute("lang", "fr");
  });

  test("the guides page leads to every guide, and a guide to the App Store", async ({ page }) => {
    await page.goto("/guides");
    const cards = page.getByRole("main").getByRole("heading", { level: 2 }).getByRole("link");
    expect(await cards.count()).toBe(GUIDE_SLUGS.fr.length);
    await cards.first().click();
    await expect(page).toHaveURL(/\/guides\/[a-z-]+$/);
    await expect(page.getByRole("heading", { level: 1 })).toBeVisible();
    await expect(page.locator('a[data-umami-event-placement="guide"]')).toHaveAttribute("href", /apps\.apple\.com/);
  });

  test("a guide never scrolls sideways on a phone", async ({ page }) => {
    await page.setViewportSize({ width: 360, height: 780 });
    await page.goto("/guides/surcharge-progressive");
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
    expect(overflow).toBe(0);
  });
});

test.describe("analytics events", () => {
  // No tracker loads outside Vercel production: a stand-in `window.umami` records what the site sends.
  test.beforeEach(async ({ page }) => {
    await page.addInitScript(() => {
      const events: [string, unknown][] = [];
      Object.assign(window, { __events: events, umami: { track: (name: string, data: unknown) => events.push([name, data]) } });
    });
  });

  const events = (page: Page) => page.evaluate(() => (window as unknown as { __events: [string, Record<string, unknown>][] }).__events);

  test("the home page reports its funnel, scroll depth, FAQ questions and the simulator", async ({ page }) => {
    await page.goto("/");
    await expect.poll(() => events(page)).toContainEqual(["section-view", { section: "hero" }]);

    await page.getByRole("slider", { name: "Sommeil" }).fill("5");
    await page.locator("details[data-faq='prix'] summary").click();
    await scrollToBottom(page);

    await expect.poll(() => events(page)).toEqual(
      expect.arrayContaining([
        ["simulator-use", { control: "sleep" }],
        ["faq-open", { question: "prix" }],
        ["section-view", { section: "simulator" }],
        ["section-view", { section: "faq" }],
        ["section-view", { section: "final-cta" }],
        ["scroll-depth", { depth: 25 }],
        ["scroll-depth", { depth: 100 }],
      ]),
    );
    const all = await events(page);
    // Once each per page load, and the folding of the FAQ after hydration is not counted.
    expect(all.filter(([name]) => name === "simulator-use")).toHaveLength(1);
    expect(all.filter(([name]) => name === "faq-open")).toHaveLength(1);
    expect(all.filter(([name, data]) => name === "scroll-depth" && data.depth === 100)).toHaveLength(1);
  });

  test("a guide card reports guide-open and still navigates, and the end of the guide is reported", async ({ page }) => {
    await page.goto("/guides");
    await page.getByRole("main").getByRole("heading", { level: 2 }).getByRole("link").first().click();
    await expect(page).toHaveURL(/\/guides\/[a-z-]+$/);
    const slug = new URL(page.url()).pathname.split("/").pop();
    // A client-side navigation keeps the page's memory, the event list included.
    expect(await events(page)).toContainEqual(["guide-open", { slug, placement: "index" }]);
    await scrollToBottom(page);
    await expect.poll(() => events(page)).toContainEqual(["guide-read-end", { slug }]);
  });

  test("the 404 page reports the address that was asked for", async ({ page }) => {
    await page.goto("/nowhere-to-be-found");
    await expect.poll(() => events(page)).toContainEqual(["not-found", { path: "/nowhere-to-be-found" }]);
  });
});
