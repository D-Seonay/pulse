import type { Metadata } from "next";
import { isValidElement } from "react";
import { describe, expect, it, vi } from "vitest";
import EnglishShareLayout, { metadata as englishLayoutMetadata } from "@/app/(en-share)/layout";
import EnglishSharePage, { metadata as englishPageMetadata } from "@/app/(en-share)/en/p/page";
import EnglishLayout, { metadata as englishSiteMetadata } from "@/app/(en)/layout";
import FrenchShareLayout, { metadata as frenchLayoutMetadata } from "@/app/(fr-share)/layout";
import FrenchSharePage, { metadata as frenchPageMetadata } from "@/app/(fr-share)/p/page";
import FrenchLayout, { metadata as frenchSiteMetadata } from "@/app/(fr)/layout";
import robots from "@/app/robots";
import sitemap from "@/app/sitemap";
import { SharedProgramPage } from "@/components/shared-program/SharedProgramPage";
import { SiteDocument } from "@/components/SiteDocument";
import { APP_STORE_LIVE } from "@/lib/config";
import { SHARED_PROGRAM_PATH } from "@/lib/i18n";
import { sharedProgramMetadata } from "./metadata";

// next/font only runs inside the Next.js compiler: the layouts are read here as trees, without their fonts.
vi.mock("next/font/google", () => {
  const font = () => ({ variable: "font" });
  return { Inter: font, Archivo: font, JetBrains_Mono: font };
});

/** Everything a page says about itself, as one text: nothing of it may come from a link. */
const said = (metadata: Metadata) => JSON.stringify(metadata);

describe("the metadata of the pages of a shared program", () => {
  it("is generic: the server never sees the program, so a link preview never shows it", () => {
    expect(sharedProgramMetadata("fr").title).toBe("Un programme partagé");
    expect(sharedProgramMetadata("en").title).toBe("A shared program");
    expect(sharedProgramMetadata("fr").description).toMatch(/programme d'entraînement/);
    expect(sharedProgramMetadata("en").description).toMatch(/training program/);
    expect(frenchPageMetadata).toEqual(sharedProgramMetadata("fr"));
    expect(englishPageMetadata).toEqual(sharedProgramMetadata("en"));
  });

  it("keeps the pages out of search engines", () => {
    expect(sharedProgramMetadata("fr").robots).toMatchObject({ index: false });
    expect(sharedProgramMetadata("en").robots).toMatchObject({ index: false });
  });

  it("gives each page its own title when it is shared", () => {
    expect(sharedProgramMetadata("fr").openGraph).toMatchObject({ title: "Un programme partagé | Pulse", locale: "fr_FR" });
    expect(sharedProgramMetadata("en").openGraph).toMatchObject({ title: "A shared program | Pulse", locale: "en_GB" });
    expect(said(sharedProgramMetadata("fr"))).not.toContain("#");
  });

  it("names no address for the page: any address the server can write is the page without its program", () => {
    // Safari shares the canonical address of a page in place of the one in the bar, and a preview may open `og:url`:
    // both would lead to « Ce lien est incomplet ». Nothing is inherited either: the layouts name no address.
    for (const metadata of [sharedProgramMetadata("fr"), sharedProgramMetadata("en"), frenchLayoutMetadata, englishLayoutMetadata]) {
      expect(metadata.alternates).toBeUndefined();
      expect(metadata.openGraph).not.toHaveProperty("url");
      expect(said(metadata)).not.toMatch(/canonical|"url"/);
    }
    for (const path of Object.values(SHARED_PROGRAM_PATH)) {
      expect(said(sharedProgramMetadata("fr"))).not.toContain(`"${path}"`);
      expect(said(sharedProgramMetadata("en"))).not.toContain(`"${path}"`);
    }
  });
});

describe("the pages of a shared program", () => {
  it("are left out of the sitemap", () => {
    const addresses = sitemap().map((entry) => new URL(entry.url).pathname);
    expect(addresses.length).toBeGreaterThan(4);
    for (const path of Object.values(SHARED_PROGRAM_PATH)) expect(addresses).not.toContain(path);
  });

  it("stay readable by a robot, which finds there that they are not to be indexed", () => {
    const rules = [robots().rules].flat();
    const disallowed = rules.flatMap((rule) => [rule.disallow ?? []].flat());
    for (const path of Object.values(SHARED_PROGRAM_PATH)) expect(disallowed).not.toContain(path);
  });

  it("render the page in their language", () => {
    const french = FrenchSharePage();
    const english = EnglishSharePage();
    expect(isValidElement(french) && french.type).toBe(SharedProgramPage);
    expect(isValidElement(english) && english.type).toBe(SharedProgramPage);
    expect(french.props).toEqual({ locale: "fr" });
    expect(english.props).toEqual({ locale: "en" });
  });
});

describe("the root layouts of the pages of a shared program", () => {
  it("load the audience script without error reports: an error message could quote the program", () => {
    const french = FrenchShareLayout({ children: null });
    const english = EnglishShareLayout({ children: null });
    expect(french.type).toBe(SiteDocument);
    expect(english.type).toBe(SiteDocument);
    expect(french.props).toMatchObject({ locale: "fr", errorReports: false });
    expect(english.props).toMatchObject({ locale: "en", errorReports: false });
  });

  it("leave the error reports on for the rest of the site", () => {
    for (const layout of [FrenchLayout({ children: null }), EnglishLayout({ children: null })]) {
      expect(layout.type).toBe(SiteDocument);
      expect(layout.props.errorReports ?? true).toBe(true);
    }
  });

  it("carry the title template and the description of the site", () => {
    expect(frenchLayoutMetadata.title).toEqual(frenchSiteMetadata.title);
    expect(englishLayoutMetadata.title).toEqual(englishSiteMetadata.title);
    expect(frenchLayoutMetadata.metadataBase).toEqual(frenchSiteMetadata.metadataBase);
  });

  it.runIf(APP_STORE_LIVE)("do not show Safari's own banner, which opens the app without the program", () => {
    expect(frenchSiteMetadata.other).toHaveProperty("apple-itunes-app");
    expect(englishSiteMetadata.other).toHaveProperty("apple-itunes-app");
    expect(said(frenchLayoutMetadata)).not.toContain("apple-itunes-app");
    expect(said(englishLayoutMetadata)).not.toContain("apple-itunes-app");
  });
});
