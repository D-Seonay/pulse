import { describe, expect, it } from "vitest";
import fs from "node:fs";
import path from "node:path";
import { FAQ, FAQ_EN } from "@/components/sections/faq-data";
import { HOME_LANGUAGES } from "./i18n";
import { appleItunesMeta, homeJsonLd, jsonLdScript, PAGE_DESCRIPTION, PAGE_META, PAGE_TITLE } from "./seo";
import { homeAlternates, rootMetadata } from "./site-metadata";

const PUBLIC = path.resolve(import.meta.dirname, "../../public");

describe("homeJsonLd", () => {
  const graph = (homeJsonLd("https://pulse.example") as { "@graph": Record<string, unknown>[] })["@graph"];
  const byType = (type: string) => graph.find((node) => node["@type"] === type)!;

  it("describes a free iOS health application in French, with its App Store page", () => {
    const app = byType("MobileApplication");
    expect(app.name).toBe("Pulse — Récupération & Muscu");
    expect(app.operatingSystem).toBe("iOS 26");
    expect(app.applicationCategory).toBe("HealthApplication");
    expect(app.inLanguage).toEqual(["fr", "en"]);
    expect(app.offers).toEqual({ "@type": "Offer", price: "0", priceCurrency: "EUR" });
    expect(app.installUrl).toMatch(/^https:\/\/apps\.apple\.com\/fr\/app\/.+\/id6829265826$/);
    expect(app.url).toBe("https://pulse.example");
  });

  it("claims no rating, since the page shows no reviews", () => {
    expect(JSON.stringify(graph)).not.toMatch(/Rating|Review/);
  });

  it("names the publisher once and links the site and the app to it", () => {
    const publisher = byType("Organization");
    expect(publisher).toMatchObject({ name: "Seonay Studio", url: "https://seonay.com" });
    expect(byType("WebSite").publisher).toEqual({ "@id": publisher["@id"] });
    expect(byType("MobileApplication").publisher).toEqual({ "@id": publisher["@id"] });
  });

  it("gives the site the same other names in both languages, « Pulse Recovery » first", () => {
    const english = (homeJsonLd("https://pulse.example", "en") as { "@graph": Record<string, unknown>[] })["@graph"];
    const site = english.find((node) => node["@type"] === "WebSite")!;
    expect((byType("WebSite").alternateName as string[])[0]).toBe("Pulse Recovery");
    expect(site.alternateName).toEqual(byType("WebSite").alternateName);
  });

  it("marks up the FAQ the page shows, question for question", () => {
    const faq = byType("FAQPage").mainEntity as { name: string; acceptedAnswer: { text: string } }[];
    expect(faq.map((entry) => entry.name)).toEqual(FAQ.map((entry) => entry.question));
    expect(faq.map((entry) => entry.acceptedAnswer.text)).toEqual(FAQ.map((entry) => entry.answer));
  });

  it("points every screenshot at a file that exists", () => {
    for (const url of byType("MobileApplication").screenshot as string[]) {
      const file = path.join(PUBLIC, url.replace("https://pulse.example", ""));
      expect(fs.existsSync(file), url).toBe(true);
    }
    const icon = (byType("MobileApplication").image as string).replace("https://pulse.example", "");
    expect(fs.existsSync(path.join(PUBLIC, icon))).toBe(true);
  });
});

describe("homeJsonLd, English page", () => {
  const graph = (homeJsonLd("https://pulse.example", "en") as { "@graph": Record<string, unknown>[] })["@graph"];
  const byType = (type: string) => graph.find((node) => node["@type"] === type)!;

  it("describes the same app under its English name, at the address of the English page", () => {
    const app = byType("MobileApplication");
    expect(app.name).toBe("Pulse - Recovery & Gym Log");
    expect(app["@id"]).toBe("https://pulse.example/#app");
    expect(app.url).toBe("https://pulse.example/en");
    expect(app.inLanguage).toEqual(["fr", "en"]);
    expect(app.description).toBe(PAGE_META.en.description);
    expect(app.installUrl).toMatch(/\/app\/id6829265826$/);
    expect(app.featureList).toContain("In English and French");
  });

  it("marks up the English FAQ, in English", () => {
    const faq = byType("FAQPage");
    expect(faq.inLanguage).toBe("en");
    expect(faq["@id"]).toBe("https://pulse.example/en/#faq");
    expect((faq.mainEntity as { name: string }[]).map((entry) => entry.name)).toEqual(FAQ_EN.map((entry) => entry.question));
  });

  it("claims no rating either", () => {
    expect(JSON.stringify(graph)).not.toMatch(/Rating|Review/);
  });
});

describe("hreflang", () => {
  it("gives both home pages the same fr, en and x-default alternates, and each its own canonical", () => {
    expect(HOME_LANGUAGES).toEqual({ fr: "/", en: "/en", "x-default": "/" });
    expect(homeAlternates("fr")).toEqual({ canonical: "/", languages: HOME_LANGUAGES });
    expect(homeAlternates("en")).toEqual({ canonical: "/en", languages: HOME_LANGUAGES });
  });

  it("leaves the alternates out of the root layouts, so the legal notice does not inherit them", () => {
    expect(rootMetadata("fr").alternates).toBeUndefined();
    expect(rootMetadata("en").alternates).toBeUndefined();
  });

  it("writes each root layout's title, description and Open Graph locale in its language", () => {
    expect(rootMetadata("fr")).toMatchObject({ description: PAGE_DESCRIPTION, openGraph: { locale: "fr_FR" } });
    expect(rootMetadata("en")).toMatchObject({
      title: { default: PAGE_META.en.title },
      description: PAGE_META.en.description,
      openGraph: { locale: "en_GB", alternateLocale: ["fr_FR"] },
    });
  });
});

describe("appleItunesMeta", () => {
  it("returns the Smart App Banner tag once the app is live", () => {
    expect(appleItunesMeta(true)).toEqual({ "apple-itunes-app": "app-id=6829265826" });
  });
  it("returns nothing before the release", () => {
    expect(appleItunesMeta(false)).toEqual({});
  });
});

describe("page metadata", () => {
  it("keeps the title under 60 characters and the description under 160, so neither is cut", () => {
    expect(PAGE_TITLE.length).toBeLessThanOrEqual(60);
    expect(PAGE_DESCRIPTION.length).toBeLessThanOrEqual(160);
    expect(PAGE_META.en.title.length).toBeLessThanOrEqual(60);
    expect(PAGE_META.en.description.length).toBeLessThanOrEqual(160);
  });

  it("says the same in English, in the words of the English store sheet", () => {
    expect(PAGE_META.en.title).toMatch(/^Pulse/);
    for (const word of ["recovery score", "strength", "iPhone"]) expect(PAGE_META.en.title).toContain(word);
    for (const word of ["Free", "HRV", "No subscription"]) expect(PAGE_META.en.description).toContain(word);
  });

  it("says what the app is in the words people search for", () => {
    expect(PAGE_TITLE).toMatch(/^Pulse/);
    for (const word of ["récupération", "musculation", "iPhone"]) expect(PAGE_TITLE).toContain(word);
    for (const word of ["gratuite", "VFC", "Sans abonnement"]) expect(PAGE_DESCRIPTION).toContain(word);
  });
});

describe("jsonLdScript", () => {
  it("never lets a < close the script tag", () => {
    const out = jsonLdScript({ a: "</script><b>" });
    expect(out).not.toContain("<");
    expect(JSON.parse(out)).toEqual({ a: "</script><b>" });
  });
});
