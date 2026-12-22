import { renderToStaticMarkup } from "react-dom/server";
import { beforeAll, describe, expect, it } from "vitest";
import { FAQ, FAQ_EN } from "@/components/sections/faq-data";
import { FEATURES, FEATURES_EN } from "@/components/sections/features-data";
import { HomePage } from "./HomePage";

/** Le HTML servi d'un accueil, lu comme un document : ce que voit un visiteur sans JavaScript, ou un moteur. */
const serve = (locale: "fr" | "en") =>
  new DOMParser().parseFromString(renderToStaticMarkup(<HomePage locale={locale} />), "text/html");

/** Des mots que seule la version française emploie : aucun ne doit rester sur la page anglaise. */
const FRENCH_ONLY =
  /\b(séance|séances|récupération|sommeil|nuit|données|gratuit|compléments|fonctionnalités|confidentialité|télécharger|chaque|ton|tes|avec|dans)\b/i;

describe("HomePage, English version", () => {
  let en: Document;
  let fr: Document;
  beforeAll(() => {
    en = serve("en");
    fr = serve("fr");
  });

  it("has one h1, in English", () => {
    const titles = en.querySelectorAll("h1");
    expect(titles).toHaveLength(1);
    expect(titles[0].textContent).toBe("Your night decides your workout.");
  });

  it("keeps the same sections and the same anchors as the French page", () => {
    const anchors = (doc: Document) => [...doc.querySelectorAll("section[id]")].map((section) => section.id);
    expect(anchors(en)).toEqual(["top", "score", "fonctionnalites", "confidentialite", "chiffres", "guides", "faq"]);
    expect(anchors(en)).toEqual(anchors(fr));
    expect(en.querySelectorAll("h2")).toHaveLength(fr.querySelectorAll("h2").length);
  });

  it("names the same sections and questions for the analytics in both languages", () => {
    const sections = (doc: Document) =>
      [...doc.querySelectorAll("[data-track-section]")].map((element) => element.getAttribute("data-track-section"));
    expect(sections(fr)).toEqual(["score", "features", "privacy", "numbers", "guides", "faq", "final-cta"]);
    expect(sections(en)).toEqual(sections(fr));
    const questions = (doc: Document) =>
      [...doc.querySelectorAll("details[data-faq-question]")].map((element) => element.getAttribute("data-faq-question"));
    expect(questions(fr)).toEqual(FAQ.map((entry) => entry.id));
    expect(questions(en)).toEqual(questions(fr));
  });

  it("counts the clicks that leave the page with Umami's attributes", () => {
    for (const [doc, target] of [
      [fr, "en"],
      [en, "fr"],
    ] as const) {
      const switches = doc.querySelectorAll(`a[hreflang="${target}"]`);
      expect(switches.length).toBeGreaterThan(0);
      for (const link of switches) {
        expect(link.getAttribute("data-umami-event")).toBe("locale-switch");
        expect(link.getAttribute("data-umami-event-locale")).toBe(target);
      }
      for (const link of doc.querySelectorAll('a[href^="mailto:"]')) {
        expect(link.getAttribute("data-umami-event")).toBe("email-click");
      }
      for (const link of doc.querySelectorAll('a[target="_blank"]')) {
        expect(["privacy-open", "support-open", "outbound-click"]).toContain(link.getAttribute("data-umami-event"));
      }
      // Next.js links navigate on the client: Umami's own click handling would reload the page.
      for (const link of doc.querySelectorAll('a[href^="/"]:not([hreflang]):not([target])')) {
        expect(link.hasAttribute("data-umami-event"), link.getAttribute("href")!).toBe(false);
      }
    }
  });

  it("serves every feature and every answer in English", () => {
    const text = en.body.textContent!;
    for (const feature of FEATURES_EN) {
      expect(text).toContain(feature.title);
      expect(text).toContain(feature.lead);
      for (const point of feature.points) expect(text).toContain(point);
    }
    for (const entry of FAQ_EN) {
      expect(text).toContain(entry.question);
      expect(text).toContain(entry.answer);
    }
    expect(text).not.toContain(FEATURES[0].title);
    expect(text).not.toContain(FAQ[0].question);
  });

  it("leaves no French in its headings, links, buttons and labels", () => {
    const visible = [...en.querySelectorAll("h1, h2, h3, a, button, label, summary, dt")];
    for (const element of visible) {
      if (element.getAttribute("lang") === "fr") continue;
      const text = `${element.textContent} ${element.getAttribute("aria-label") ?? ""}`;
      expect(text, text).not.toMatch(FRENCH_ONLY);
    }
    for (const element of en.querySelectorAll("[aria-label]")) {
      // Les écrans dessinés gardent leurs libellés français, mais leur description est en anglais.
      expect(element.getAttribute("aria-label")!, element.outerHTML.slice(0, 80)).not.toMatch(FRENCH_ONLY);
    }
  });

  it("says the screens are shown in French, on the page and in every description of a capture", () => {
    expect(en.body.textContent).toContain("The screens here show the app in French. Pulse is in English too.");
    const captures = [...en.querySelectorAll('img[src*="screens"]')].filter((image) => image.getAttribute("alt"));
    expect(captures.length).toBeGreaterThanOrEqual(5);
    for (const image of captures) expect(image.getAttribute("alt")).toMatch(/shown in French/);
    expect(fr.body.textContent).not.toContain("shown in French");
  });

  it("puts the English badge on every App Store link, toward the listing shown in English", () => {
    const links = [...en.querySelectorAll('a[href^="https://apps.apple.com"]')];
    expect(links.length).toBeGreaterThanOrEqual(3);
    for (const link of links) {
      expect(link.getAttribute("href")).toContain("l=en-GB");
      expect(link.getAttribute("href")).toContain("pt=129703446&ct=site&mt=8");
      expect(link.getAttribute("aria-label")).toBe("Download Pulse on the App Store");
      expect(link.querySelector("img")?.getAttribute("src")).toBe("/badges/app-store-en.svg");
    }
    for (const link of fr.querySelectorAll('a[href^="https://apps.apple.com"]')) {
      expect(link.getAttribute("href")).not.toContain("l=en-GB");
      expect(link.querySelector("img")?.getAttribute("src")).toBe("/badges/app-store-fr.svg");
    }
  });

  it("links each version to the other, in the language of the destination", () => {
    const toFrench = [...en.querySelectorAll('a[hreflang="fr"]')];
    const toEnglish = [...fr.querySelectorAll('a[hreflang="en"]')];
    expect(toFrench.length).toBeGreaterThanOrEqual(2);
    expect(toEnglish.length).toBeGreaterThanOrEqual(2);
    for (const link of toFrench) {
      expect(link.getAttribute("href")).toBe("/");
      expect(link.getAttribute("lang")).toBe("fr");
    }
    for (const link of toEnglish) {
      expect(link.getAttribute("href")).toBe("/en");
      expect(link.getAttribute("lang")).toBe("en");
    }
  });

  it("carries its own structured data, with the English name and the English FAQ", () => {
    const data = JSON.parse(en.querySelector('script[type="application/ld+json"]')!.textContent!) as {
      "@graph": Record<string, unknown>[];
    };
    const app = data["@graph"].find((node) => node["@type"] === "MobileApplication")!;
    expect(app.name).toBe("Pulse - Recovery & Gym Log");
    const faq = data["@graph"].find((node) => node["@type"] === "FAQPage")!;
    expect(faq.inLanguage).toBe("en");
  });

  it("says « Available on iPhone » in the hero, with the caveat on countries next to the badge (#193)", () => {
    const hero = en.querySelector("#top")!;
    expect(hero.textContent).toContain("Available on iPhone");
    expect(hero.textContent).not.toContain("·");
    expect(hero.querySelector(".dev-badge")?.textContent).toContain("Not yet on the App Store in every country.");
    expect(fr.querySelector("#top .dev-badge p")).toBeNull();
  });

  it("shows the App Store badge before the title, and the badge only fades in", () => {
    for (const doc of [en, fr]) {
      const badge = doc.querySelector("#top .dev-badge")!;
      expect(badge.querySelector('a[href^="https://apps.apple.com"]')).not.toBeNull();
      // Ni flou ni retard propre : le badge suit l'horloge du fondu de globals.css (0,6 s), pas celle du titre.
      expect(badge.closest(".dev-emerge")).toBeNull();
      expect(badge.getAttribute("style")).toBeNull();
    }
  });

  it("no longer says anywhere that the app is only in French", () => {
    expect(fr.body.textContent).not.toMatch(/uniquement en français/);
    expect(fr.body.textContent).toContain("L'app est en français et en anglais.");
    expect(en.body.textContent).toContain("The app is available in English and French.");
  });
});
