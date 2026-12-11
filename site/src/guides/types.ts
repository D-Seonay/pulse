import type { ReactNode } from "react";
import type { Locale } from "@/lib/i18n";

/** Ce qui relie les deux versions d'un même guide : la même clé en français et en anglais. */
export type GuideKey =
  | "sleep"
  | "hrv"
  | "restingHeartRate"
  | "restDays"
  | "soreness"
  | "setsPerMuscle"
  | "progressiveOverload"
  | "recoveryTime"
  | "restBetweenSets"
  | "recoveryScore";

/** Une source citée en bas d'un guide : l'étude ou le texte, et un lien qui s'ouvre partout (PubMed, site officiel). */
export type GuideSource = { label: string; url: string };

/** Une partie d'un guide : son ancre (pour le sommaire), son titre et son texte. */
export type GuideSection = { id: string; title: string; content: ReactNode };

/** Une question de fin de guide. La réponse est du texte simple : elle sert aussi aux données structurées. */
export type GuideQuestion = { question: string; answer: string };

/**
 * Un guide : une page qui répond à une question que des gens tapent dans un moteur de recherche, puis montre ce que
 * Pulse fait de cette question. Rien n'y promet plus que le build publié, et rien n'y tient lieu d'avis médical.
 */
export type Guide = {
  key: GuideKey;
  locale: Locale;
  slug: string;
  /** Le titre de la page (h1). */
  title: string;
  /** Le titre de l'onglet et du résultat de recherche, sans « | Pulse » (le gabarit l'ajoute) : 50 caractères au plus. */
  metaTitle: string;
  /** La description du résultat de recherche : 160 caractères au plus. */
  description: string;
  /** La réponse courte, en tête de page : ce qu'il faut retenir si on ne lit que ça. */
  answer: string;
  /** Les deux lignes du titre de la carte Open Graph. */
  ogTitle: [string, string];
  /** Date de publication et de dernière mise à jour, au format AAAA-MM-JJ. */
  published: string;
  updated: string;
  /** Le temps de lecture annoncé, en minutes. */
  minutes: number;
  sections: GuideSection[];
  /** Ce que Pulse fait de la question : un titre et un paragraphe, fidèles à l'app publiée. */
  pulse: { title: string; text: string };
  faq: GuideQuestion[];
  sources: GuideSource[];
  /** Les guides proposés en fin de page, par leur clé. */
  related: GuideKey[];
};
