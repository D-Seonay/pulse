import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { FaqCollapse } from "@/components/visual/FaqCollapse";
import type { EventData } from "@/lib/analytics";
import { GuideReadSentinel } from "./GuideReadSentinel";
import { ScrollDepth } from "./ScrollDepth";
import { SectionViews } from "./SectionViews";
import { TrackedLink } from "./TrackedLink";

vi.mock("next/navigation", () => ({ usePathname: () => window.location.pathname }));

/** A stand-in IntersectionObserver whose entries the test decides. */
class FakeObserver {
  static instances: FakeObserver[] = [];
  observed = new Set<Element>();
  constructor(private callback: IntersectionObserverCallback) {
    FakeObserver.instances.push(this);
  }
  observe(element: Element) {
    this.observed.add(element);
  }
  unobserve(element: Element) {
    this.observed.delete(element);
  }
  disconnect() {
    this.observed.clear();
  }
  /** Reports `element` as intersecting, if it is still observed. */
  enter(element: Element) {
    if (!this.observed.has(element)) return;
    const entry = { target: element, isIntersecting: true } as IntersectionObserverEntry;
    this.callback([entry], this as unknown as IntersectionObserver);
  }
}

function enterAll(element: Element) {
  for (const observer of FakeObserver.instances) observer.enter(element);
}

let track: ReturnType<typeof vi.fn<(name: string, data?: EventData) => unknown>>;

beforeEach(() => {
  track = vi.fn();
  window.umami = { track };
  FakeObserver.instances = [];
  vi.stubGlobal("IntersectionObserver", FakeObserver);
});

afterEach(() => {
  cleanup();
  delete window.umami;
  window.localStorage.clear();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe("ScrollDepth", () => {
  let frames: FrameRequestCallback[] = [];

  /** Scrolls, then runs the next animation frame. */
  function scrollTo(scrollY: number) {
    Object.defineProperty(window, "scrollY", { value: scrollY, configurable: true });
    fireEvent.scroll(window);
    const pending = frames;
    frames = [];
    for (const callback of pending) callback(0);
  }

  beforeEach(() => {
    frames = [];
    vi.stubGlobal("requestAnimationFrame", (callback: FrameRequestCallback) => frames.push(callback));
    Object.defineProperty(window, "innerHeight", { value: 1000, configurable: true });
    Object.defineProperty(document.documentElement, "scrollHeight", { value: 4000, configurable: true });
  });

  it("reports 50 and 90 % once each per page view, with the kind of page", () => {
    render(<ScrollDepth />);
    scrollTo(500);
    expect(track).not.toHaveBeenCalled();
    scrollTo(1000);
    expect(track).toHaveBeenCalledWith("scroll-depth", { depth: 50, page: "home" });
    scrollTo(1200);
    scrollTo(3000);
    expect(track).toHaveBeenCalledWith("scroll-depth", { depth: 90, page: "home" });
    scrollTo(0);
    scrollTo(3000);
    expect(track).toHaveBeenCalledTimes(2);
  });

  it("reports both depths when the page jumps straight to the bottom", () => {
    render(<ScrollDepth />);
    scrollTo(3000);
    expect(track.mock.calls).toEqual([
      ["scroll-depth", { depth: 50, page: "home" }],
      ["scroll-depth", { depth: 90, page: "home" }],
    ]);
  });
});

describe("SectionViews", () => {
  it("reports each marked section once, by its name", () => {
    render(
      <>
        <section data-track-section="features" />
        <section data-track-section="faq" />
        <section />
        <SectionViews />
      </>,
    );
    const [features, faq] = document.querySelectorAll("[data-track-section]");
    enterAll(features);
    enterAll(features);
    enterAll(faq);
    expect(track.mock.calls).toEqual([
      ["section-view", { section: "features" }],
      ["section-view", { section: "faq" }],
    ]);
  });
});

describe("GuideReadSentinel", () => {
  it("reports the guide as read once its end comes into view, once", () => {
    const { container } = render(<GuideReadSentinel guide="apple-watch-hrv" locale="en" />);
    const sentinel = container.querySelector("[data-guide-end]")!;
    expect(track).not.toHaveBeenCalled();
    enterAll(sentinel);
    enterAll(sentinel);
    expect(track).toHaveBeenCalledTimes(1);
    expect(track).toHaveBeenCalledWith("guide-read", { guide: "apple-watch-hrv", locale: "en" });
  });
});

describe("TrackedLink", () => {
  it("sends its event on click and stays a plain link", () => {
    render(
      <TrackedLink href="/guides/surcharge-progressive" event="guide-open" eventData={{ guide: "surcharge-progressive", placement: "home" }}>
        Surcharge progressive
      </TrackedLink>,
    );
    const link = screen.getByRole("link", { name: "Surcharge progressive" });
    expect(link).toHaveAttribute("href", "/guides/surcharge-progressive");
    expect(link).not.toHaveAttribute("data-umami-event");
    link.addEventListener("click", (event) => event.preventDefault());
    fireEvent.click(link);
    expect(track).toHaveBeenCalledWith("guide-open", { guide: "surcharge-progressive", placement: "home" });
  });
});

describe("FaqCollapse", () => {
  beforeEach(() => {
    vi.stubGlobal("matchMedia", (query: string) => ({ matches: false, media: query }));
  });

  it("reports a question when it opens, not when it closes", () => {
    render(
      <FaqCollapse>
        <details data-faq-question="prix">
          <summary>Combien ça coûte ?</summary>
          <p>Rien.</p>
        </details>
      </FaqCollapse>,
    );
    const summary = screen.getByText("Combien ça coûte ?");
    const details = summary.parentElement as HTMLDetailsElement;
    details.open = false;
    fireEvent.click(summary);
    expect(track).toHaveBeenCalledWith("faq-open", { question: "prix" });
    details.open = true;
    fireEvent.click(summary);
    expect(track).toHaveBeenCalledTimes(1);
  });

  it("sends nothing once the visitor has opted out", () => {
    window.localStorage.setItem("umami.disabled", "1");
    render(
      <FaqCollapse>
        <details data-faq-question="prix">
          <summary>Combien ça coûte ?</summary>
        </details>
      </FaqCollapse>,
    );
    fireEvent.click(screen.getByText("Combien ça coûte ?"));
    expect(track).not.toHaveBeenCalled();
  });
});
