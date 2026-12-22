import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, describe, expect, it, vi } from "vitest";
import { UMAMI_SCRIPT_URL, UMAMI_WEBSITE_ID } from "@/lib/config";
import { SiteDocument } from "./SiteDocument";

vi.mock("next/font/google", () => {
  const font = () => ({ variable: "font" });
  return { Inter: font, Archivo: font, JetBrains_Mono: font };
});
// next/script injects the tag on the client only: a plain <script> shows the attributes it is given.
vi.mock("next/script", () => ({
  default: (props: Record<string, string>) => {
    const attributes = { ...props };
    delete attributes.strategy;
    return <script {...attributes} />;
  },
}));

const tracker = (locale: "fr" | "en") =>
  new DOMParser()
    .parseFromString(renderToStaticMarkup(<SiteDocument locale={locale}>page</SiteDocument>), "text/html")
    .querySelector(`script[src="${UMAMI_SCRIPT_URL}"]`);

afterEach(() => {
  vi.unstubAllEnvs();
});

describe("SiteDocument", () => {
  it("loads the self-hosted Umami tracker in production, tagged with the page's language and with Web Vitals", () => {
    vi.stubEnv("VERCEL_ENV", "production");
    for (const locale of ["fr", "en"] as const) {
      const script = tracker(locale);
      expect(script).not.toBeNull();
      expect(script!.getAttribute("data-website-id")).toBe(UMAMI_WEBSITE_ID);
      expect(script!.getAttribute("data-tag")).toBe(locale);
      expect(script!.getAttribute("data-performance")).toBe("true");
    }
  });

  it("never sends a visitor identifier", () => {
    vi.stubEnv("VERCEL_ENV", "production");
    expect(tracker("fr")!.hasAttribute("data-distinct-id")).toBe(false);
  });

  it("loads no tracker outside production", () => {
    vi.stubEnv("VERCEL_ENV", "preview");
    expect(tracker("fr")).toBeNull();
  });
});
