import { courbatures } from "./courbatures-entrainement";
import { fcRepos } from "./frequence-cardiaque-au-repos";
import { joursDeRepos } from "./jours-de-repos-musculation";
import { seriesParMuscle } from "./series-par-muscle-par-semaine";
import { sommeil } from "./sommeil-et-musculation";
import { surchargeProgressive } from "./surcharge-progressive";
import type { Guide } from "./types";
import { vfc } from "./vfc-variabilite-cardiaque";

export type { Guide } from "./types";

/** Les guides, dans l'ordre de la page /guides : la récupération d'abord, puis l'entraînement. */
export const GUIDES: readonly Guide[] = [
  sommeil,
  vfc,
  fcRepos,
  joursDeRepos,
  courbatures,
  seriesParMuscle,
  surchargeProgressive,
];

/** L'adresse de la page des guides et celle d'un guide. */
export const GUIDES_PATH = "/guides";
export const guidePath = (slug: string) => `${GUIDES_PATH}/${slug}`;

export function guideBySlug(slug: string): Guide | undefined {
  return GUIDES.find((guide) => guide.slug === slug);
}

/** « 11 décembre 2026 » pour une date AAAA-MM-JJ, sans dépendre du fuseau du serveur. */
export function frenchDate(day: string): string {
  const [year, month, date] = day.split("-").map(Number);
  return new Intl.DateTimeFormat("fr-FR", { day: "numeric", month: "long", year: "numeric", timeZone: "UTC" }).format(
    new Date(Date.UTC(year, month - 1, date)),
  );
}
