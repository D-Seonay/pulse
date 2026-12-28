import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import {
  analyticsEnabled,
  APP_STORE_CAMPAIGN_URLS,
  APP_STORE_URLS,
  appStoreCampaignUrl,
  assertPublishable,
  PRIVACY_PATH,
  PRIVACY_URL,
  PRIVACY_URL_EN,
  PUBLIC_PAGE_REDIRECTS,
  resolveSiteUrl,
  SUPPORT_PATH,
  SUPPORT_URL,
  SUPPORT_URL_EN,
  UMAMI_WEBSITE_ID,
  umamiScriptAttributes,
} from "./config";

describe("public page redirects", () => {
  it("serves the privacy and support addresses the app and the App Store listing know", () => {
    expect(PUBLIC_PAGE_REDIRECTS.slice(0, 2).map((redirect) => redirect.source)).toEqual(["/confidentialite", "/support"]);
    expect(PUBLIC_PAGE_REDIRECTS.slice(0, 2).map((redirect) => redirect.destination)).toEqual([PRIVACY_URL, SUPPORT_URL]);
  });
  it("serves the English privacy and support pages under /en", () => {
    expect(PUBLIC_PAGE_REDIRECTS.slice(2).map((redirect) => redirect.source)).toEqual(["/en/privacy", "/en/support"]);
    expect(PUBLIC_PAGE_REDIRECTS.slice(2).map((redirect) => redirect.destination)).toEqual([PRIVACY_URL_EN, SUPPORT_URL_EN]);
    expect(PRIVACY_PATH).toEqual({ fr: "/confidentialite", en: "/en/privacy" });
    expect(SUPPORT_PATH).toEqual({ fr: "/support", en: "/en/support" });
  });
  it("redirects every address to a page that exists in docs/, in the language of the address", () => {
    for (const { destination } of PUBLIC_PAGE_REDIRECTS) {
      const file = resolve(__dirname, "../../../docs", destination.replace("https://d-seonay.github.io/pulse/", ""), "index.html");
      const html = readFileSync(file, "utf8");
      expect(html, destination).toContain(destination.endsWith("/en/") ? '<html lang="en">' : '<html lang="fr">');
    }
  });
  it("matches the privacy address written in the app's Info.plist", () => {
    const plist = readFileSync(resolve(__dirname, "../../../Pulse/Info.plist"), "utf8");
    const address = /<key>PulsePrivacyPolicyURL<\/key>\s*<string>([^<]+)<\/string>/.exec(plist)?.[1];
    expect(address).toBe("https://pulserecovery.app/confidentialite");
  });
  it("points at the repository's current GitHub Pages path", () => {
    expect(PRIVACY_URL).toBe("https://d-seonay.github.io/pulse/confidentialite/");
    expect(SUPPORT_URL).toBe("https://d-seonay.github.io/pulse/support/");
    expect(PRIVACY_URL_EN).toBe("https://d-seonay.github.io/pulse/confidentialite/en/");
    expect(SUPPORT_URL_EN).toBe("https://d-seonay.github.io/pulse/support/en/");
  });
});

describe("App Store addresses", () => {
  it("opens the French listing in French and the visitor's own store in English, with the campaign parameters on the badges only", () => {
    expect(APP_STORE_URLS.fr).toBe("https://apps.apple.com/fr/app/pulse-r%C3%A9cup%C3%A9ration-muscu/id6829265826");
    expect(APP_STORE_URLS.en).toBe("https://apps.apple.com/app/id6829265826");
    expect(APP_STORE_CAMPAIGN_URLS.fr).toBe(`${APP_STORE_URLS.fr}?pt=129703446&ct=site&mt=8`);
    expect(APP_STORE_CAMPAIGN_URLS.en).toBe(`${APP_STORE_URLS.en}?pt=129703446&ct=site&mt=8`);
  });
  it("counts the visits that come from a shared program in a campaign of their own", () => {
    expect(appStoreCampaignUrl("fr", "shared-program")).toBe(`${APP_STORE_URLS.fr}?pt=129703446&ct=shared-program&mt=8`);
    expect(appStoreCampaignUrl("en", "shared-program")).toBe(`${APP_STORE_URLS.en}?pt=129703446&ct=shared-program&mt=8`);
  });
  it("keeps the site campaign for every other badge", () => {
    expect(appStoreCampaignUrl("fr")).toBe(APP_STORE_CAMPAIGN_URLS.fr);
    expect(appStoreCampaignUrl("en", "site")).toBe(APP_STORE_CAMPAIGN_URLS.en);
  });
  it("names no country in the English addresses: Apple opens the visitor's store (#193)", () => {
    for (const url of [APP_STORE_URLS.en, APP_STORE_CAMPAIGN_URLS.en]) {
      expect(url).not.toMatch(/apps\.apple\.com\/[a-z]{2}\//);
    }
  });
});

describe("resolveSiteUrl", () => {
  it("prefers NEXT_PUBLIC_SITE_URL without trailing slash", () => {
    expect(resolveSiteUrl({ NEXT_PUBLIC_SITE_URL: "https://pulse.example/" })).toBe("https://pulse.example");
  });
  it("falls back on the Vercel production host", () => {
    expect(resolveSiteUrl({ VERCEL_PROJECT_PRODUCTION_URL: "pulse-seonay.vercel.app" })).toBe("https://pulse-seonay.vercel.app");
  });
  it("defaults to localhost", () => {
    expect(resolveSiteUrl({})).toBe("http://localhost:3000");
  });
});

describe("assertPublishable", () => {
  it("throws in Vercel production without a contact e-mail", () => {
    expect(() => assertPublishable({ VERCEL_ENV: "production" }, null)).toThrow(/CONTACT_EMAIL/);
  });
  it("accepts previews and local builds without e-mail", () => {
    expect(() => assertPublishable({ VERCEL_ENV: "preview" }, null)).not.toThrow();
    expect(() => assertPublishable({}, null)).not.toThrow();
  });
  it("accepts production with an e-mail", () => {
    expect(() => assertPublishable({ VERCEL_ENV: "production" }, "contact@example.com")).not.toThrow();
  });
});

describe("umamiScriptAttributes", () => {
  it("counts the site's own host only, leaves the fragment out, and turns on page speed and error reports", () => {
    expect(umamiScriptAttributes("https://pulserecovery.app")).toEqual({
      "data-website-id": UMAMI_WEBSITE_ID,
      "data-domains": "pulserecovery.app",
      "data-exclude-hash": "true",
      "data-performance": "true",
      "data-errors": "true",
    });
  });

  it("can load without error reports, and still leaves the fragment out", () => {
    const attributes = umamiScriptAttributes("https://pulserecovery.app", { errorReports: false });
    expect(attributes).not.toHaveProperty("data-errors");
    expect(attributes).toMatchObject({ "data-exclude-hash": "true", "data-performance": "true" });
  });
});

describe("analyticsEnabled", () => {
  it("loads Umami on the Vercel production build only", () => {
    expect(analyticsEnabled({ VERCEL_ENV: "production" })).toBe(true);
    expect(analyticsEnabled({ VERCEL_ENV: "preview" })).toBe(false);
    expect(analyticsEnabled({})).toBe(false);
  });
});
