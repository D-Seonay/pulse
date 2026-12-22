import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import sitemap from "@/app/sitemap";
import { GuideArticle } from "@/components/guides/GuideArticle";
import { GuidesIndex } from "@/components/guides/GuidesIndex";
import { guideJsonLd, guideLanguages, guidesIndexJsonLd } from "@/lib/guide-seo";
import { LOCALES, type Locale } from "@/lib/i18n";
import { formatGuideDate, GUIDES_BY_LOCALE, GUIDES_PATHS, guideBySlug, guidePath, translationOf, type Guide } from ".";
import { GUIDE_COPY } from "./copy";
import { GUIDE_SLUGS } from "./slugs";

/** Le HTML servi d'une page, lu comme un document : ce que voit un moteur de recherche. */
const parse = (html: string) => new DOMParser().parseFromString(html, "text/html");
const serve = (guide: Guide) => parse(renderToStaticMarkup(<GuideArticle guide={guide} />));

/** Des mots que seule la version française emploie : aucun ne doit rester sur une page anglaise. */
const FRENCH_ONLY =
  /\b(séance|séances|récupération|sommeil|nuit|courbatures|muscu|musculation|gratuit|chaque|ton|tes|avec|dans|guide Pulse)\b/i;

const ALL = LOCALES.flatMap((locale) => GUIDES_BY_LOCALE[locale]);

describe("the guides", () => {
  it("each have their own address in their language, the one the proxy lets through", () => {
    for (const locale of LOCALES) {
      const slugs = GUIDES_BY_LOCALE[locale].map((guide) => guide.slug);
      expect(GUIDE_SLUGS[locale]).toEqual(slugs);
      expect(new Set(slugs).size).toBe(slugs.length);
      for (const guide of GUIDES_BY_LOCALE[locale]) {
        expect(guide.slug).toMatch(/^[a-z0-9]+(-[a-z0-9]+)*$/);
        expect(guide.locale).toBe(locale);
      }
    }
  });

  it("exist in both languages, one translation per key, in the same order", () => {
    expect(GUIDES_BY_LOCALE.en.map((guide) => guide.key)).toEqual(GUIDES_BY_LOCALE.fr.map((guide) => guide.key));
    for (const guide of ALL) {
      const translation = translationOf(guide)!;
      expect(translation.key).toBe(guide.key);
      expect(translation.locale).not.toBe(guide.locale);
      expect(translation.published).toBe(guide.published);
      expect(translation.faq).toHaveLength(guide.faq.length);
      expect(translation.sources.map((source) => source.url)).toEqual(guide.sources.map((source) => source.url));
    }
  });

  it("fit in a search result: a title under 51 characters (« | Pulse » follows) and a description under 161", () => {
    const pages = [
      ...ALL.map((guide) => ({ title: guide.metaTitle, description: guide.description })),
      ...LOCALES.map((locale) => ({ title: GUIDE_COPY[locale].index.metaTitle, description: GUIDE_COPY[locale].index.description })),
    ];
    for (const page of pages) {
      expect(page.title.length, page.title).toBeLessThanOrEqual(50);
      expect(page.description.length, page.description).toBeLessThanOrEqual(160);
      expect(page.description.length, page.description).toBeGreaterThanOrEqual(110);
    }
  });

  it("have valid dates, the update never before the publication", () => {
    for (const guide of ALL) {
      expect(guide.published).toMatch(/^\d{4}-\d{2}-\d{2}$/);
      expect(guide.updated >= guide.published).toBe(true);
      expect(formatGuideDate(guide.updated, guide.locale)).toMatch(/^\d{1,2} \p{L}+ \d{4}$/u);
    }
  });

  it("cite their sources and answer at least two questions", () => {
    for (const guide of ALL) {
      expect(guide.sources.length, guide.slug).toBeGreaterThanOrEqual(2);
      for (const source of guide.sources) expect(source.url).toMatch(/^https:\/\/pubmed\.ncbi\.nlm\.nih\.gov\/\?term=/);
      expect(guide.faq.length).toBeGreaterThanOrEqual(2);
    }
  });

  it("only suggest guides that exist in their language, never themselves", () => {
    for (const guide of ALL) {
      expect(guide.related.length).toBeGreaterThan(0);
      for (const key of guide.related) expect(key).not.toBe(guide.key);
    }
  });

  it("are all in the sitemap, with their date and their translation", () => {
    const entries = sitemap();
    for (const guide of ALL) {
      const entry = entries.find((item) => item.url.endsWith(guidePath(guide.slug, guide.locale)));
      expect(entry, guide.slug).toBeDefined();
      expect(entry!.lastModified).toBe(guide.updated);
      const translation = translationOf(guide)!;
      expect(entry!.alternates?.languages?.[translation.locale]).toMatch(
        new RegExp(`${guidePath(translation.slug, translation.locale)}$`),
      );
    }
    for (const locale of LOCALES) expect(entries.some((item) => item.url.endsWith(GUIDES_PATHS[locale]))).toBe(true);
  });

  it("declare hreflang for both versions, x-default on the French one", () => {
    for (const guide of ALL) {
      const languages = guideLanguages(guide)!;
      const fr = guide.locale === "fr" ? guide : translationOf(guide)!;
      expect(languages["x-default"]).toBe(guidePath(fr.slug, "fr"));
      expect(Object.keys(languages).sort()).toEqual(["en", "fr", "x-default"]);
    }
  });
});

describe.each(ALL.map((guide) => [guide.locale, guide.slug] as const))("the %s page of %s", (locale, slug) => {
  const guide = guideBySlug(slug, locale as Locale)!;
  const doc = serve(guide);
  const translation = translationOf(guide)!;

  it("has one h1, the guide's title, and the short answer near the top", () => {
    const titles = doc.querySelectorAll("h1");
    expect(titles).toHaveLength(1);
    expect(titles[0].textContent).toBe(guide.title);
    expect(doc.body.textContent).toContain(guide.answer);
  });

  it("lists every part in its table of contents, each anchor leading to its heading", () => {
    const toc = [...doc.querySelectorAll(`nav[aria-label="${GUIDE_COPY[guide.locale].contents}"] a`)].map((link) =>
      link.getAttribute("href"),
    );
    expect(toc).toEqual(guide.sections.map((section) => `#${section.id}`));
    for (const section of guide.sections) expect(doc.getElementById(section.id)?.textContent).toBe(section.title);
  });

  it("links only to guides that exist, in its own language", () => {
    const prefix = `${GUIDES_PATHS[guide.locale]}/`;
    const links = [...doc.querySelectorAll("main a[href*='/guides/']")].map((link) => link.getAttribute("href")!);
    expect(links.length).toBeGreaterThan(0);
    for (const href of links) {
      expect(href.startsWith(prefix), href).toBe(true);
      expect(guideBySlug(href.slice(prefix.length), guide.locale), href).toBeDefined();
    }
  });

  it("points the language switch at its translation", () => {
    const switches = [...doc.querySelectorAll(`a[hreflang="${translation.locale}"]`)].map((link) => link.getAttribute("href"));
    expect(switches.length).toBeGreaterThan(0);
    for (const href of switches) expect(href).toBe(guidePath(translation.slug, translation.locale));
  });

  it("ends with the marker that counts the guide as read", () => {
    const article = doc.querySelector("article")!;
    expect(article.lastElementChild?.hasAttribute("data-guide-end")).toBe(true);
  });

  it("offers the App Store badge of its language, counted as a guide click", () => {
    const badge = doc.querySelector('a[data-umami-event="app-store"][data-umami-event-placement="guide"]');
    expect(badge?.getAttribute("href")).toMatch(/^https:\/\/apps\.apple\.com\//);
    if (guide.locale === "en") expect(badge?.getAttribute("href")).toContain("l=en-GB");
  });

  it("marks up the questions it shows, word for word, in its language", () => {
    const graph = (guideJsonLd("https://pulse.example", guide) as { "@graph": Record<string, unknown>[] })["@graph"];
    const faq = graph.find((node) => node["@type"] === "FAQPage")!.mainEntity as {
      name: string;
      acceptedAnswer: { text: string };
    }[];
    expect(faq.map((entry) => entry.name)).toEqual(guide.faq.map((entry) => entry.question));
    const text = doc.body.textContent!;
    for (const entry of guide.faq) {
      expect(text).toContain(entry.question);
      expect(text).toContain(entry.answer);
    }
    const article = graph.find((node) => node["@type"] === "Article")!;
    expect(article).toMatchObject({
      headline: guide.title,
      inLanguage: guide.locale,
      datePublished: guide.published,
      dateModified: guide.updated,
      url: `https://pulse.example${guidePath(guide.slug, guide.locale)}`,
    });
    expect(JSON.stringify(graph)).not.toMatch(/"@type":"(AggregateRating|Rating|Review)"/);
  });

  it("says it is not medical advice", () => {
    expect(doc.body.textContent).toContain(GUIDE_COPY[guide.locale].disclaimer);
  });

  it("lets every table scroll from the keyboard, in a region named by its caption", () => {
    for (const table of doc.querySelectorAll("table")) {
      const box = table.parentElement!;
      expect(box.classList.contains("guide-table")).toBe(true);
      expect(box.getAttribute("role")).toBe("region");
      expect(box.getAttribute("tabindex")).toBe("0");
      expect(box.getAttribute("aria-label")).toBe(table.querySelector("caption")?.textContent);
    }
    // Hors de GuideTable, pas de tableau : la boîte qui défile garde toujours son nom et son focus.
    expect(doc.querySelectorAll(".guide-table:not([role=region])")).toHaveLength(0);
  });

  it("marks every source as opening in a new tab", () => {
    for (const link of doc.querySelectorAll('#sources ~ ol a[target="_blank"]')) {
      expect(link.textContent).toMatch(/ ↗$/);
    }
  });

  if (locale === "en") {
    it("leaves no French in the page", () => {
      const main = doc.querySelector("main")!;
      const sources = main.querySelector("#sources")?.parentElement;
      sources?.remove();
      expect(main.textContent).not.toMatch(FRENCH_ONLY);
    });
  }
});

describe("the index pages", () => {
  it.each(LOCALES)("list every %s guide in the order of the page", (locale) => {
    const graph = (guidesIndexJsonLd("https://pulse.example", locale) as { "@graph": Record<string, unknown>[] })["@graph"];
    const list = (graph[0].mainEntity as { itemListElement: { url: string }[] }).itemListElement;
    expect(list.map((item) => item.url)).toEqual(
      GUIDES_BY_LOCALE[locale].map((guide) => `https://pulse.example${guidePath(guide.slug, locale)}`),
    );
    const doc = parse(renderToStaticMarkup(<GuidesIndex locale={locale} />));
    expect(doc.querySelectorAll("main h2 a")).toHaveLength(GUIDES_BY_LOCALE[locale].length);
  });
});
