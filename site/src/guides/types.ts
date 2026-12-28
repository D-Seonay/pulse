import type { ReactNode } from "react";
import type { Locale } from "@/lib/i18n";

/** What links the two versions of one guide: the same key in French and in English. */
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
  | "recoveryScore"
  | "whoopAlternative";

/** A source cited at the end of a guide: the study or text, and a link that opens anywhere (PubMed, official site). */
export type GuideSource = { label: string; url: string };

/** A section of a guide: its anchor (for the table of contents), its title and its text. */
export type GuideSection = { id: string; title: string; content: ReactNode };

/** A question at the end of a guide. The answer is plain text: it also feeds the structured data. */
export type GuideQuestion = { question: string; answer: string };

/**
 * A guide: a page that answers a question people type into a search engine, then shows what Pulse does with that
 * question. Nothing in it promises more than the published build, and nothing in it stands in for medical advice.
 */
export type Guide = {
  key: GuideKey;
  locale: Locale;
  slug: string;
  /** The page title (h1). */
  title: string;
  /** The tab and search result title, without « | Pulse » (the template adds it): 50 characters at most. */
  metaTitle: string;
  /** The search result's description: 160 characters at most. */
  description: string;
  /** The short answer, at the top of the page: what to remember if this is all one reads. */
  answer: string;
  /** The two title lines of the Open Graph card. */
  ogTitle: [string, string];
  /** Publication date and last update date, in YYYY-MM-DD format. */
  published: string;
  updated: string;
  /** The announced reading time, in minutes. */
  minutes: number;
  sections: GuideSection[];
  /** What Pulse does with the question: a title and a paragraph, faithful to the published app. */
  pulse: { title: string; text: string };
  faq: GuideQuestion[];
  sources: GuideSource[];
  /** The guides suggested at the end of the page, by their key. */
  related: GuideKey[];
};
