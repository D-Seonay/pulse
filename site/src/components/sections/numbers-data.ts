/**
 * The figures of the numbers band. Each one is true and checkable: `source` is a
 * path from the repository root to a file that proves it, and
 * numbers-data.test.ts reads those files (the exercise count and the baseline
 * window are recomputed from the catalogue and the calculator).
 */
import type { Locale } from "@/lib/i18n";

export type NumberFigure = {
  value: string;
  label: string;
  /** The same label in English, for the /en page. */
  labelEn: string;
  source: string;
};

export const NUMBERS: NumberFigure[] = [
  { value: "0", label: "publicité", labelEn: "ads", source: "docs/app-store/fiche.md" },
  { value: "0", label: "serveur pour tes données de santé", labelEn: "servers for your health data", source: "docs/app-store/fiche.md" },
  {
    value: "14",
    label: "nuits pour ta ligne de base",
    labelEn: "nights for your baseline",
    source: "Packages/PulseRecoveryEngine/Sources/PulseRecoveryEngine/Recovery/RecoveryCalculator.swift",
  },
  {
    value: "3",
    label: "mesures lues chaque matin",
    labelEn: "measurements read every morning",
    source: "docs/app-store/fiche.md",
  },
  {
    value: "107",
    label: "exercices au catalogue",
    labelEn: "exercises in the library",
    source: "Packages/PulseContent/Sources/PulseContent/Resources/exercises.json",
  },
];

/** The figures with the label of the requested language. */
export const numbersFor = (locale: Locale): { value: string; label: string }[] =>
  NUMBERS.map(({ value, label, labelEn }) => ({ value, label: locale === "en" ? labelEn : label }));
