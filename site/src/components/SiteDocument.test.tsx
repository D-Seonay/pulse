import { isValidElement, type ReactElement, type ReactNode } from "react";
import { afterEach, describe, expect, it, vi } from "vitest";
import { UMAMI_SCRIPT_URL } from "@/lib/config";
import { SiteDocument } from "./SiteDocument";

// next/font only runs inside the Next.js compiler: the document is read here as a tree, without its fonts.
vi.mock("next/font/google", () => {
  const font = () => ({ variable: "font" });
  return { Inter: font, Archivo: font, JetBrains_Mono: font };
});

type Element = ReactElement<Record<string, unknown>>;

/** Every element of a tree that has not been rendered, the root included. */
function elementsOf(node: ReactNode): Element[] {
  if (Array.isArray(node)) return node.flatMap(elementsOf);
  if (!isValidElement<Record<string, unknown>>(node)) return [];
  return [node, ...elementsOf(node.props.children as ReactNode)];
}

/** The audience script of a document, or undefined when it loads none. */
function audienceScript(document: ReactNode): Element | undefined {
  return elementsOf(document).find((element) => element.props.src === UMAMI_SCRIPT_URL);
}

describe("SiteDocument", () => {
  afterEach(() => vi.unstubAllEnvs());

  it("loads the audience script in production, without the fragment and with error reports", () => {
    vi.stubEnv("VERCEL_ENV", "production");
    const script = audienceScript(SiteDocument({ locale: "fr", children: null }));
    expect(script?.props).toMatchObject({ "data-exclude-hash": "true", "data-errors": "true" });
  });

  it("loads it without error reports when asked to", () => {
    vi.stubEnv("VERCEL_ENV", "production");
    const script = audienceScript(SiteDocument({ locale: "fr", errorReports: false, children: null }));
    expect(script?.props).toMatchObject({ "data-exclude-hash": "true" });
    expect(script?.props).not.toHaveProperty("data-errors");
  });

  it("loads no audience script outside production", () => {
    vi.stubEnv("VERCEL_ENV", "preview");
    expect(audienceScript(SiteDocument({ locale: "fr", children: null }))).toBeUndefined();
  });
});
