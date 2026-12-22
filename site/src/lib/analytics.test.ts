import { afterEach, describe, expect, it, vi } from "vitest";
import { outboundTarget, pageKind, scrollDepthPercent, trackEvent, UMAMI_OPT_OUT_KEY } from "./analytics";

afterEach(() => {
  delete window.umami;
  window.localStorage.clear();
  vi.restoreAllMocks();
});

describe("trackEvent", () => {
  it("sends the event and its data to Umami", () => {
    const track = vi.fn();
    window.umami = { track };
    trackEvent("section-view", { section: "faq" });
    expect(track).toHaveBeenCalledWith("section-view", { section: "faq" });
  });

  it("does nothing before the tracker has loaded, or where it never loads", () => {
    expect(() => trackEvent("faq-open", { question: "prix" })).not.toThrow();
  });

  it("sends nothing once the visitor has opted out", () => {
    const track = vi.fn();
    window.umami = { track };
    window.localStorage.setItem(UMAMI_OPT_OUT_KEY, "1");
    trackEvent("guide-read", { guide: "apple-watch-hrv", locale: "en" });
    expect(track).not.toHaveBeenCalled();
  });

  it("never throws, whether the tracker throws or its request fails", async () => {
    window.umami = {
      track: () => {
        throw new Error("blocked");
      },
    };
    expect(() => trackEvent("scroll-depth", { depth: 50, page: "home" })).not.toThrow();

    const failed = Promise.reject(new Error("offline"));
    const catchSpy = vi.spyOn(failed, "catch");
    window.umami = { track: () => failed };
    trackEvent("scroll-depth", { depth: 90, page: "home" });
    expect(catchSpy).toHaveBeenCalled();
    await failed.catch(() => {});
  });
});

describe("pageKind", () => {
  it("tells the home pages, the guides and the other pages apart", () => {
    expect(pageKind("/")).toBe("home");
    expect(pageKind("/en")).toBe("home");
    expect(pageKind("/en/")).toBe("home");
    expect(pageKind("/guides/sommeil-et-musculation")).toBe("guide");
    expect(pageKind("/en/guides/apple-watch-hrv")).toBe("guide");
    expect(pageKind("/guides")).toBe("other");
    expect(pageKind("/en/guides")).toBe("other");
    expect(pageKind("/mentions-legales")).toBe("other");
    expect(pageKind("/en/legal")).toBe("other");
  });
});

describe("scrollDepthPercent", () => {
  it("measures where the bottom of the viewport is, from 0 to 100", () => {
    expect(scrollDepthPercent(0, 800, 4000)).toBe(20);
    expect(scrollDepthPercent(1200, 800, 4000)).toBe(50);
    expect(scrollDepthPercent(3200, 800, 4000)).toBe(100);
    expect(scrollDepthPercent(3500, 800, 4000)).toBe(100);
    expect(scrollDepthPercent(0, 800, 0)).toBe(0);
  });
});

describe("outboundTarget", () => {
  it("names a link by its host, without www", () => {
    expect(outboundTarget("https://seonay.com")).toBe("seonay.com");
    expect(outboundTarget("https://www.example.org/page")).toBe("example.org");
    expect(outboundTarget("https://pubmed.ncbi.nlm.nih.gov/123/")).toBe("pubmed.ncbi.nlm.nih.gov");
    expect(outboundTarget("not a url")).toBe("unknown");
  });
});
