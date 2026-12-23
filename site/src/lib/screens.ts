import type { Locale } from "./i18n";

/**
 * The app's five raw captures (6.7-inch iPhone, 1290 × 2796, JPEG): in French in public/screens/, and
 * in English in public/screens/en/ under the same name, as they are taken on the iPhone.
 */
export const SCREEN_NAMES = ["today", "workout", "planning", "stats", "profile"] as const;
export type ScreenName = (typeof SCREEN_NAMES)[number];

/** Reads the list next.config.ts collects at build time (« today,stats »), ignoring what is not a known capture. */
export function parseScreenList(value: string | undefined): ScreenName[] {
  const names = (value ?? "").split(",").map((name) => name.trim());
  return SCREEN_NAMES.filter((name) => names.includes(name));
}

/**
 * The English captures present in public/screens/en/ at build time: next.config.ts collects them and writes them
 * into PULSE_EN_SCREENS, which Next.js replaces with its value in both server and browser code.
 * Without it (tests, or no English capture), the English page shows the French captures.
 */
export const ENGLISH_SCREENS: readonly ScreenName[] = parseScreenList(process.env.PULSE_EN_SCREENS);

/** An English alt text that says the capture shows the app in French: « …, shown in French: … ». */
export function shownInFrench(alt: string): string {
  const colon = alt.indexOf(":");
  return colon === -1 ? `${alt} Shown in French.` : `${alt.slice(0, colon)}, shown in French${alt.slice(colon)}`;
}

/**
 * A capture in the page's language: the English one when it exists, the French one otherwise, and in that case an
 * alt text that says so. `alt` is the screen's description in the page's language.
 */
export function capture(
  name: ScreenName,
  locale: Locale,
  alt: string,
  english: readonly ScreenName[] = ENGLISH_SCREENS,
): { src: string; alt: string } {
  if (locale === "fr") return { src: `/screens/${name}.jpg`, alt };
  if (english.includes(name)) return { src: `/screens/en/${name}.jpg`, alt };
  return { src: `/screens/${name}.jpg`, alt: shownInFrench(alt) };
}

/** True when every capture exists in English: only the drawn screens then remain in French. */
export const allScreensInEnglish = (english: readonly ScreenName[] = ENGLISH_SCREENS): boolean =>
  SCREEN_NAMES.every((name) => english.includes(name));
