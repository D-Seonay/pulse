import { act, cleanup, fireEvent, render, screen } from "@testing-library/react";
import { renderToStaticMarkup } from "react-dom/server";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { GuideArticle } from "@/components/guides/GuideArticle";
import { GuidesIndex } from "@/components/guides/GuidesIndex";
import { HomePage } from "@/components/HomePage";
import { Faq } from "@/components/sections/Faq";
import { Footer } from "@/components/sections/Footer";
import { Nav } from "@/components/sections/Nav";
import { ScoreSimulator } from "@/components/sections/ScoreSimulator";
import { guideBySlug } from "@/guides";
import { HOME_SECTIONS, resetAnalyticsForTests } from "@/lib/analytics";
import { NotFoundEvent } from "./NotFoundEvent";
import { reachedDepths, ScrollDepth } from "./ScrollDepth";
import { SectionViews } from "./SectionViews";
import { SeenOnce } from "./SeenOnce";
import { TrackedLink } from "./TrackedLink";

type Observer = { callback: IntersectionObserverCallback; observed: Element[]; options?: IntersectionObserverInit };

let observers: Observer[];
let umami: { track: ReturnType<typeof vi.fn<(name: string, data?: object) => void>> };

/** Brings an observed element into view, as the browser would. */
function reveal(element: Element) {
  for (const observer of observers) {
    if (!observer.observed.includes(element)) continue;
    act(() =>
      observer.callback(
        [{ target: element, isIntersecting: true } as unknown as IntersectionObserverEntry],
        {} as IntersectionObserver,
      ),
    );
  }
}

beforeEach(() => {
  resetAnalyticsForTests();
  umami = { track: vi.fn<(name: string, data?: object) => void>() };
  window.umami = umami;
  observers = [];
  vi.stubGlobal(
    "matchMedia",
    vi.fn((query: string) => ({
      matches: false,
      media: query,
      addEventListener: vi.fn(),
      removeEventListener: vi.fn(),
    })),
  );
  vi.spyOn(HTMLCanvasElement.prototype, "getContext").mockReturnValue(null);
  vi.stubGlobal(
    "IntersectionObserver",
    class {
      entry: Observer;
      constructor(callback: IntersectionObserverCallback, options?: IntersectionObserverInit) {
        this.entry = { callback, observed: [], options };
        observers.push(this.entry);
      }
      observe(element: Element) {
        this.entry.observed.push(element);
      }
      unobserve(element: Element) {
        this.entry.observed = this.entry.observed.filter((observed) => observed !== element);
      }
      disconnect() {
        this.entry.observed = [];
      }
    },
  );
});

afterEach(() => {
  cleanup();
  delete window.umami;
  resetAnalyticsForTests();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
});

describe("SectionViews", () => {
  it("sends section-view once per home section, the first time it is seen", () => {
    render(
      <>
        {Object.keys(HOME_SECTIONS).map((id) => (
          <section key={id} id={id} />
        ))}
        <SectionViews />
      </>,
    );
    const hero = document.getElementById("top")!;
    const faq = document.getElementById("faq")!;
    reveal(hero);
    reveal(faq);
    reveal(hero);
    expect(umami.track.mock.calls).toEqual([
      ["section-view", { section: "hero" }],
      ["section-view", { section: "faq" }],
    ]);
    expect(observers[0].options?.rootMargin).toBe("-33% 0px -33% 0px");
  });

  it("watches every section of the real home page", () => {
    render(<HomePage locale="en" />);
    const watched = observers.flatMap((observer) => observer.observed.map((element) => element.id));
    expect(watched).toEqual(expect.arrayContaining(Object.keys(HOME_SECTIONS)));
    reveal(document.getElementById("telecharger")!);
    expect(umami.track).toHaveBeenCalledWith("section-view", { section: "final-cta" });
  });
});

describe("ScrollDepth", () => {
  it("counts how far down the bottom of the screen has been", () => {
    expect(reachedDepths(800, 4000)).toEqual([]);
    expect(reachedDepths(1000, 4000)).toEqual([25]);
    expect(reachedDepths(3100, 4000)).toEqual([25, 50, 75]);
    expect(reachedDepths(3999, 4000)).toEqual([25, 50, 75, 100]);
    expect(reachedDepths(500, 0)).toEqual([]);
  });

  it("sends each depth once, after the visitor scrolls", () => {
    vi.spyOn(window, "requestAnimationFrame").mockImplementation((callback) => {
      // Runs the frame at once; its id 0 lets the next scroll ask for another frame.
      callback(0);
      return 0;
    });
    vi.spyOn(document.documentElement, "scrollHeight", "get").mockReturnValue(4000);
    vi.stubGlobal("innerHeight", 800);
    render(<ScrollDepth />);
    expect(umami.track).not.toHaveBeenCalled();

    const scrollTo = (y: number) => {
      vi.stubGlobal("scrollY", y);
      fireEvent.scroll(window);
    };
    scrollTo(1300);
    scrollTo(1300);
    scrollTo(0);
    scrollTo(3200);
    expect(umami.track.mock.calls).toEqual([
      ["scroll-depth", { depth: 25 }],
      ["scroll-depth", { depth: 50 }],
      ["scroll-depth", { depth: 75 }],
      ["scroll-depth", { depth: 100 }],
    ]);
  });
});

describe("SeenOnce and the end of a guide", () => {
  it("sends its event the first time it is seen, and only then", () => {
    const { container } = render(<SeenOnce event="guide-read-end" eventData={{ slug: "x" }} />);
    expect(umami.track).not.toHaveBeenCalled();
    reveal(container.firstElementChild!);
    reveal(container.firstElementChild!);
    expect(umami.track.mock.calls).toEqual([["guide-read-end", { slug: "x" }]]);
  });

  it("marks the end of every guide article with its slug", () => {
    const guide = guideBySlug("sommeil-et-musculation", "fr")!;
    const { container } = render(<GuideArticle guide={guide} />);
    const marker = container.querySelector("article > div[aria-hidden='true']:last-child")!;
    expect(marker).not.toBeNull();
    reveal(marker);
    expect(umami.track).toHaveBeenCalledWith("guide-read-end", { slug: "sommeil-et-musculation" });
  });
});

describe("guide links", () => {
  it("sends guide-open with the slug and the list it was picked from, and keeps the client-side navigation", () => {
    render(<GuidesIndex locale="en" />);
    const link = screen.getByRole("link", { name: "Apple Watch HRV: how to read it to know if you've recovered" });
    const click = new MouseEvent("click", { bubbles: true, cancelable: true });
    link.dispatchEvent(click);
    expect(umami.track).toHaveBeenCalledWith("guide-open", { slug: "apple-watch-hrv", placement: "index" });
    // Not a data-umami-event attribute: the tracker would cancel the Next.js navigation.
    expect(link).not.toHaveAttribute("data-umami-event");
  });

  it("tags the cards of the home page and of a guide's further reading", () => {
    const home = new DOMParser().parseFromString(renderToStaticMarkup(<HomePage locale="fr" />), "text/html");
    expect(home.querySelectorAll("#guides article a").length).toBe(3);

    render(<TrackedLink href="/guides/x" event="guide-open" eventData={{ slug: "x", placement: "related" }}>x</TrackedLink>);
    fireEvent.click(screen.getByRole("link", { name: "x" }));
    expect(umami.track).toHaveBeenCalledWith("guide-open", { slug: "x", placement: "related" });
  });

  it("counts clicks on a guide's PubMed sources as outbound links", () => {
    const guide = guideBySlug("sommeil-et-musculation", "fr")!;
    const doc = new DOMParser().parseFromString(renderToStaticMarkup(<GuideArticle guide={guide} />), "text/html");
    const sources = [...doc.querySelectorAll('a[target="_blank"][href*="pubmed"]')];
    expect(sources.length).toBeGreaterThan(0);
    for (const link of sources) {
      expect(link.getAttribute("data-umami-event")).toBe("outbound-link");
      expect(link.getAttribute("data-umami-event-target")).toBe("guide-source");
    }
  });
});

describe("FAQ", () => {
  it("sends faq-open with the question's stable id when a visitor opens it, not when it folds", () => {
    const { container } = render(<Faq locale="en" />);
    const details = container.querySelector<HTMLDetailsElement>("details[data-faq='prix']")!;
    // The folding after hydration closes every question: nothing to count.
    details.dispatchEvent(new Event("toggle"));
    expect(details.open).toBe(false);
    expect(umami.track).not.toHaveBeenCalled();

    details.open = true;
    details.dispatchEvent(new Event("toggle"));
    expect(umami.track.mock.calls).toEqual([["faq-open", { question: "prix" }]]);
  });

  it("counts the support link as an outbound link", () => {
    render(<Faq />);
    const link = screen.getByRole("link", { name: /assistance/i });
    expect(link).toHaveAttribute("data-umami-event", "outbound-link");
    expect(link).toHaveAttribute("data-umami-event-target", "support");
  });
});

describe("ScoreSimulator", () => {
  it("sends simulator-use once, with the first slider touched and never its value", () => {
    render(<ScoreSimulator />);
    fireEvent.change(screen.getByRole("slider", { name: "Variabilité cardiaque" }), { target: { value: "10" } });
    fireEvent.change(screen.getByRole("slider", { name: "Sommeil" }), { target: { value: "5" } });
    expect(umami.track.mock.calls).toEqual([["simulator-use", { control: "hrv" }]]);
  });
});

describe("language switch and outbound links", () => {
  it("tags every link to the other language with its destination", () => {
    render(
      <>
        <Nav locale="fr" />
        <Footer locale="fr" />
      </>,
    );
    const switches = [...document.querySelectorAll('a[hreflang="en"]')];
    expect(switches.length).toBe(3);
    for (const link of switches) {
      expect(link).toHaveAttribute("data-umami-event", "language-switch");
      expect(link).toHaveAttribute("data-umami-event-to", "en");
    }
  });

  it("tags the footer's studio, privacy, support and contact links", () => {
    const { container } = render(<Footer locale="en" />);
    const targets = [...container.querySelectorAll('a[data-umami-event="outbound-link"]')].map((link) =>
      link.getAttribute("data-umami-event-target"),
    );
    expect(targets).toEqual(["studio", "privacy", "support", "contact"]);
  });
});

describe("NotFoundEvent", () => {
  it("sends not-found with the address that was asked for", () => {
    window.history.pushState({}, "", "/en/nowhere");
    render(<NotFoundEvent />);
    expect(umami.track).toHaveBeenCalledWith("not-found", { path: "/en/nowhere" });
    window.history.pushState({}, "", "/");
  });
});
