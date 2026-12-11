/**
 * Les adresses des guides, sans leur contenu : `proxy.ts` les lit à chaque requête vers /guides/…, sans charger le
 * texte des guides. Un test vérifie que la liste suit GUIDES.
 */
export const GUIDE_SLUGS: readonly string[] = [
  "sommeil-et-musculation",
  "vfc-variabilite-cardiaque",
  "frequence-cardiaque-au-repos",
  "jours-de-repos-musculation",
  "courbatures-entrainement",
  "series-par-muscle-par-semaine",
  "surcharge-progressive",
];
