/**
 * Custom Umami events sent from code. Clicks on links that leave the page (App Store badge, mailto, support, privacy
 * policy, other language, external sites) are tracked by Umami itself through `data-umami-event` attributes: a full
 * navigation happens there anyway. Everything else (Next.js client links, observers, the FAQ) goes through
 * `trackEvent`, because Umami's automatic click handling can cancel a click and reload the page.
 *
 * Event data never carries personal data: only small, fixed keys (a page kind, a section, a guide slug, a placement).
 * The legal notice (/mentions-legales, /en/legal) lists what is measured: keep it in step.
 */

/**
 * Umami's tracker sends nothing while this localStorage key is set (read in the Umami tracker source;
 * docs: docs.umami.is/docs/exclude-my-own-visits). The choice applies to this site in this browser only.
 */
export const UMAMI_OPT_OUT_KEY = "umami.disabled";

/** The events sent with `trackEvent`. Names are kebab-case and at most 50 characters, as Umami requires. */
export type AnalyticsEvent = "scroll-depth" | "section-view" | "faq-open" | "guide-open" | "guide-read";

export type EventData = Record<string, string | number>;

type UmamiTracker = { track: (name: string, data?: EventData) => unknown };

declare global {
  interface Window {
    umami?: UmamiTracker;
  }
}

/** True when the visitor used "Stop counting me" on the legal notice. */
export function isOptedOut(): boolean {
  try {
    return Boolean(window.localStorage.getItem(UMAMI_OPT_OUT_KEY));
  } catch {
    return false;
  }
}

/**
 * Sends a custom event to Umami. Does nothing on the server, before the tracker has loaded, on previews (no tracker)
 * or once the visitor has opted out, and never throws: measurement must not break the page.
 */
export function trackEvent(name: AnalyticsEvent, data?: EventData): void {
  try {
    if (typeof window === "undefined" || isOptedOut()) return;
    const tracker = window.umami;
    if (!tracker || typeof tracker.track !== "function") return;
    const result = tracker.track(name, data);
    if (result instanceof Promise) result.catch(() => {});
  } catch {
    // Measurement is best effort.
  }
}

export type PageKind = "home" | "guide" | "other";

/** The kind of page an address shows: a home page (/, /en), a guide (/guides/<slug>, /en/guides/<slug>) or another. */
export function pageKind(pathname: string): PageKind {
  const path = pathname.replace(/\/+$/, "") || "/";
  if (path === "/" || path === "/en") return "home";
  if (/^(?:\/en)?\/guides\/[^/]+$/.test(path)) return "guide";
  return "other";
}

/** The scroll depths reported once per page view, in percent of the page height. */
export const SCROLL_DEPTHS = [50, 90] as const;

/** How far down the page the bottom of the viewport is, in percent of the page height (0 to 100). */
export function scrollDepthPercent(scrollTop: number, viewportHeight: number, pageHeight: number): number {
  if (pageHeight <= 0) return 0;
  return Math.min(100, Math.max(0, ((scrollTop + viewportHeight) / pageHeight) * 100));
}

/** The host of an outbound link without "www.", sent as the `target` of `outbound-click` (e.g. "seonay.com"). */
export function outboundTarget(url: string): string {
  try {
    return new URL(url).hostname.replace(/^www\./, "");
  } catch {
    return "unknown";
  }
}
