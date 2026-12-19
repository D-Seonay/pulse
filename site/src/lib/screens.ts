import type { Locale } from "./i18n";

/**
 * Les cinq captures brutes de l'app (iPhone 6,7 pouces, 1290 × 2796, JPEG) : en français dans public/screens/, et
 * en anglais dans public/screens/en/ sous le même nom, à mesure qu'elles sont prises sur l'iPhone.
 */
export const SCREEN_NAMES = ["today", "workout", "planning", "stats", "profile"] as const;
export type ScreenName = (typeof SCREEN_NAMES)[number];

/** Lit la liste que next.config.ts relève au build (« today,stats »), en ignorant ce qui n'est pas une capture connue. */
export function parseScreenList(value: string | undefined): ScreenName[] {
  const names = (value ?? "").split(",").map((name) => name.trim());
  return SCREEN_NAMES.filter((name) => names.includes(name));
}

/**
 * Les captures anglaises présentes dans public/screens/en/ au moment du build : next.config.ts les relève et les
 * inscrit dans PULSE_EN_SCREENS, que Next.js remplace par sa valeur dans le code du serveur comme du navigateur.
 * Sans elle (tests, ou aucune capture anglaise), la page anglaise montre les captures françaises.
 */
export const ENGLISH_SCREENS: readonly ScreenName[] = parseScreenList(process.env.PULSE_EN_SCREENS);

/** Un texte alternatif anglais qui dit que la capture montre l'app en français : « …, shown in French: … ». */
export function shownInFrench(alt: string): string {
  const colon = alt.indexOf(":");
  return colon === -1 ? `${alt} Shown in French.` : `${alt.slice(0, colon)}, shown in French${alt.slice(colon)}`;
}

/**
 * Une capture dans la langue de la page : l'anglaise quand elle existe, la française sinon, et dans ce cas un texte
 * alternatif qui le dit. `alt` est la description de l'écran dans la langue de la page.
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

/** Vrai quand toutes les captures existent en anglais : seuls les écrans dessinés restent alors en français. */
export const allScreensInEnglish = (english: readonly ScreenName[] = ENGLISH_SCREENS): boolean =>
  SCREEN_NAMES.every((name) => english.includes(name));
