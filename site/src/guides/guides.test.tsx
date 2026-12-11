import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import sitemap from "@/app/sitemap";
import { GuideArticle } from "@/components/guides/GuideArticle";
import { guideJsonLd, GUIDES_INDEX_META, guidesIndexJsonLd } from "@/lib/guide-seo";
import { frenchDate, GUIDES, guideBySlug, guidePath } from ".";
import { GUIDE_SLUGS } from "./slugs";

/** Le HTML servi d'un guide, lu comme un document : ce que voit un moteur de recherche. */
const serve = (slug: string) =>
  new DOMParser().parseFromString(renderToStaticMarkup(<GuideArticle guide={guideBySlug(slug)!} />), "text/html");

describe("the guides", () => {
  it("each have their own address, the one the proxy lets through", () => {
    const slugs = GUIDES.map((guide) => guide.slug);
    expect(GUIDE_SLUGS).toEqual(slugs);
    expect(new Set(slugs).size).toBe(slugs.length);
    for (const slug of slugs) expect(slug).toMatch(/^[a-z0-9]+(-[a-z0-9]+)*$/);
  });

  it("fit in a search result: a title under 51 characters (« | Pulse » follows) and a description under 161", () => {
    const pages = [
      ...GUIDES.map((guide) => ({ title: guide.metaTitle, description: guide.description })),
      GUIDES_INDEX_META,
    ];
    for (const guide of pages) {
      const title = guide.title;
      expect(title.length, title).toBeLessThanOrEqual(50);
      expect(guide.description.length, guide.description).toBeLessThanOrEqual(160);
      expect(guide.description.length, guide.description).toBeGreaterThanOrEqual(110);
    }
  });

  it("have valid dates, the update never before the publication", () => {
    for (const guide of GUIDES) {
      expect(guide.published).toMatch(/^\d{4}-\d{2}-\d{2}$/);
      expect(guide.updated >= guide.published).toBe(true);
      expect(frenchDate(guide.updated)).toMatch(/^\d{1,2} \p{L}+ \d{4}$/u);
    }
  });

  it("cite their sources and answer at least two questions", () => {
    for (const guide of GUIDES) {
      expect(guide.sources.length, guide.slug).toBeGreaterThanOrEqual(2);
      for (const source of guide.sources) expect(source.url).toMatch(/^https:\/\/pubmed\.ncbi\.nlm\.nih\.gov\/\?term=/);
      expect(guide.faq.length).toBeGreaterThanOrEqual(2);
    }
  });

  it("only suggest guides that exist, never themselves", () => {
    for (const guide of GUIDES) {
      expect(guide.related.length).toBeGreaterThan(0);
      for (const slug of guide.related) {
        expect(guideBySlug(slug), `${guide.slug} → ${slug}`).toBeDefined();
        expect(slug).not.toBe(guide.slug);
      }
    }
  });

  it("are all in the sitemap, with their date", () => {
    const entries = sitemap();
    for (const guide of GUIDES) {
      const entry = entries.find((item) => item.url.endsWith(guidePath(guide.slug)));
      expect(entry, guide.slug).toBeDefined();
      expect(entry!.lastModified).toBe(guide.updated);
    }
    expect(entries.some((item) => item.url.endsWith("/guides"))).toBe(true);
  });
});

describe.each(GUIDES.map((guide) => guide.slug))("the page of %s", (slug) => {
  const guide = guideBySlug(slug)!;
  const doc = serve(slug);

  it("has one h1, the guide's title, and the short answer near the top", () => {
    const titles = doc.querySelectorAll("h1");
    expect(titles).toHaveLength(1);
    expect(titles[0].textContent).toBe(guide.title);
    expect(doc.body.textContent).toContain(guide.answer);
  });

  it("lists every part in its table of contents, each anchor leading to its heading", () => {
    const toc = [...doc.querySelectorAll('nav[aria-label="Sommaire"] a')].map((link) => link.getAttribute("href"));
    expect(toc).toEqual(guide.sections.map((section) => `#${section.id}`));
    for (const section of guide.sections) expect(doc.getElementById(section.id)?.textContent).toBe(section.title);
  });

  it("links only to guides that exist", () => {
    const links = [...doc.querySelectorAll('a[href^="/guides/"]')].map((link) => link.getAttribute("href")!);
    expect(links.length).toBeGreaterThan(0);
    for (const href of links) expect(guideBySlug(href.replace("/guides/", "")), href).toBeDefined();
  });

  it("offers the App Store badge, counted as a guide click", () => {
    const badge = doc.querySelector('a[data-umami-event="app-store"][data-umami-event-placement="guide"]');
    expect(badge?.getAttribute("href")).toMatch(/^https:\/\/apps\.apple\.com\//);
  });

  it("marks up the questions it shows, word for word", () => {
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
      datePublished: guide.published,
      dateModified: guide.updated,
      url: `https://pulse.example${guidePath(guide.slug)}`,
    });
    expect(JSON.stringify(graph)).not.toMatch(/"@type":"(AggregateRating|Rating|Review)"/);
  });

  it("says it is not medical advice", () => {
    expect(doc.body.textContent).toContain("pas un avis médical");
  });
});

describe("guidesIndexJsonLd", () => {
  it("lists every guide in the order of the page", () => {
    const graph = (guidesIndexJsonLd("https://pulse.example") as { "@graph": Record<string, unknown>[] })["@graph"];
    const list = (graph[0].mainEntity as { itemListElement: { url: string }[] }).itemListElement;
    expect(list.map((item) => item.url)).toEqual(GUIDES.map((guide) => `https://pulse.example${guidePath(guide.slug)}`));
  });
});
