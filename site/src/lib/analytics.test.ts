import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { eventAttributes, resetAnalyticsForTests, track } from "./analytics";

describe("track", () => {
  beforeEach(() => {
    vi.useFakeTimers();
    resetAnalyticsForTests();
  });

  afterEach(() => {
    resetAnalyticsForTests();
    delete window.umami;
    vi.useRealTimers();
  });

  it("sends the event to Umami with its data", () => {
    const umami = { track: vi.fn() };
    window.umami = umami;
    track("faq-open", { question: "prix" });
    expect(umami.track).toHaveBeenCalledWith("faq-open", { question: "prix" });
  });

  it("holds events fired before the tracker loads, then sends them in order", () => {
    track("section-view", { section: "hero" });
    track("not-found", { path: "/nope" });
    const umami = { track: vi.fn() };
    window.umami = umami;
    vi.advanceTimersByTime(300);
    expect(umami.track.mock.calls).toEqual([
      ["section-view", { section: "hero" }],
      ["not-found", { path: "/nope" }],
    ]);
  });

  it("drops held events when no tracker shows up: local builds, previews, blockers", () => {
    track("section-view", { section: "hero" });
    vi.advanceTimersByTime(11_000);
    const umami = { track: vi.fn() };
    window.umami = umami;
    vi.advanceTimersByTime(1_000);
    expect(umami.track).not.toHaveBeenCalled();
    // A tracker that loads very late still gets the events fired after it.
    track("scroll-depth", { depth: 50 });
    expect(umami.track).toHaveBeenCalledWith("scroll-depth", { depth: 50 });
  });

  it("never throws, even when the tracker does", () => {
    window.umami = {
      track: () => {
        throw new Error("blocked");
      },
    };
    expect(() => track("simulator-use", { control: "sleep" })).not.toThrow();
  });
});

describe("eventAttributes", () => {
  it("writes the attributes Umami's tracker reads on a click", () => {
    expect(eventAttributes("outbound-link", { target: "studio" })).toEqual({
      "data-umami-event": "outbound-link",
      "data-umami-event-target": "studio",
    });
    expect(eventAttributes("guide-open", { slug: "sommeil-et-musculation", placement: "home" })).toEqual({
      "data-umami-event": "guide-open",
      "data-umami-event-slug": "sommeil-et-musculation",
      "data-umami-event-placement": "home",
    });
  });
});
