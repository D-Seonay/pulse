import type { AppStorePlacement } from "./config";
import type { Locale } from "./i18n";

/**
 * Custom events sent to Umami (self-hosted, cookieless). Every event carries the page's URL and the `data-tag` of the
 * tracker (the page's language) on its own: the data below only says what happened, never who did it. No value typed
 * by the visitor, no identifier.
 */

/** The home page sections, in order, keyed by their anchor. */
export const HOME_SECTIONS = {
  top: "hero",
  score: "simulator",
  fonctionnalites: "features",
  confidentialite: "privacy",
  chiffres: "numbers",
  guides: "guides",
  faq: "faq",
  telecharger: "final-cta",
} as const;
export type HomeSection = (typeof HOME_SECTIONS)[keyof typeof HOME_SECTIONS];

export const SCROLL_DEPTHS = [25, 50, 75, 100] as const;
export type ScrollDepth = (typeof SCROLL_DEPTHS)[number];

/** Where a link to a guide sits: the home page teaser, the guides index, or "read next" under a guide. */
export type GuidePlacement = "home" | "index" | "related";

/** Links that leave the site, or the site's pages served elsewhere (GitHub Pages). */
export type OutboundTarget =
  | "studio"
  | "privacy"
  | "support"
  | "contact"
  | "guide-source"
  | "vercel"
  | "umami";

export type SimulatorControl = "sleep" | "hrv" | "rhr";

export type AnalyticsEvents = {
  "app-store": { placement: AppStorePlacement };
  "section-view": { section: HomeSection };
  "scroll-depth": { depth: ScrollDepth };
  "faq-open": { question: string };
  "simulator-use": { control: SimulatorControl };
  "guide-open": { slug: string; placement: GuidePlacement };
  "guide-read-end": { slug: string };
  "language-switch": { to: Locale };
  "outbound-link": { target: OutboundTarget };
  "not-found": { path: string };
};
export type AnalyticsEventName = keyof AnalyticsEvents;

type EventData = Record<string, string | number>;
type Umami = { track: (name: string, data?: EventData) => unknown };

declare global {
  interface Window {
    umami?: Umami;
  }
}

/** The tracker loads after the page is interactive: events fired before it are held this long, then dropped. */
const WAIT_FOR_TRACKER_MS = 10_000;
const POLL_MS = 250;
const MAX_PENDING = 20;

let pending: [string, EventData][] = [];
let waitingSince: number | undefined;
let gaveUp = false;
let timer: ReturnType<typeof setTimeout> | undefined;

function send(umami: Umami, name: string, data: EventData) {
  try {
    umami.track(name, data);
  } catch {
    // Analytics must never break the page.
  }
}

function flush() {
  timer = undefined;
  const umami = window.umami;
  if (umami) {
    const queued = pending;
    pending = [];
    for (const [name, data] of queued) send(umami, name, data);
    return;
  }
  if (Date.now() - (waitingSince ?? 0) >= WAIT_FOR_TRACKER_MS) {
    // No tracker: development, previews, e2e runs, or a blocker. Umami itself honours the opt-out.
    pending = [];
    gaveUp = true;
    return;
  }
  timer = setTimeout(flush, POLL_MS);
}

/**
 * Sends a custom event to Umami. Does nothing on the server, nor when the tracker never loads (local builds,
 * Vercel previews, content blockers). With the "Ne plus me compter" opt-out, the tracker loads but sends nothing.
 */
export function track<Name extends AnalyticsEventName>(name: Name, data: AnalyticsEvents[Name]): void {
  if (typeof window === "undefined") return;
  const umami = window.umami;
  if (umami && pending.length === 0) {
    send(umami, name, data);
    return;
  }
  if (gaveUp || pending.length >= MAX_PENDING) return;
  pending.push([name, data]);
  waitingSince ??= Date.now();
  timer ??= setTimeout(flush, umami ? 0 : POLL_MS);
}

/**
 * The attributes Umami's tracker reads on a link or button to send an event on click, without any JavaScript of
 * ours: `data-umami-event` and one `data-umami-event-<key>` per value. For plain `<a>` and `<button>` only: on a
 * Next.js `<Link>` the tracker's click handler would turn the client-side navigation into a full page load, so those
 * use `TrackedLink`.
 */
export function eventAttributes<Name extends AnalyticsEventName>(
  name: Name,
  data: AnalyticsEvents[Name],
): Record<`data-umami-event${string}`, string> {
  const attributes: Record<`data-umami-event${string}`, string> = { "data-umami-event": name };
  for (const [key, value] of Object.entries(data)) attributes[`data-umami-event-${key}`] = String(value);
  return attributes;
}

/** Test helper: forgets held events and the "no tracker" verdict. */
export function resetAnalyticsForTests() {
  if (timer) clearTimeout(timer);
  timer = undefined;
  pending = [];
  waitingSince = undefined;
  gaveUp = false;
}
