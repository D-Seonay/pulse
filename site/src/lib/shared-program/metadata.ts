import type { Metadata } from "next";
import { OG_LOCALE, SHARED_PROGRAM_PATH, type Locale } from "@/lib/i18n";

/**
 * What the pages of a shared program say about themselves. The server never sees the program, which follows `#` in
 * the address: the title, the description and the share card are the same for every link, and the title stays as it
 * is in the browser too, since the audience script sends it.
 */
export const SHARED_PROGRAM_META: Record<Locale, { title: string; description: string; card: [string, string]; caption: string; alt: string }> = {
  fr: {
    title: "Un programme partagé",
    description:
      "Quelqu'un t'a envoyé un programme d'entraînement depuis Pulse. Ouvre le lien sur ton iPhone pour l'ajouter à l'app.",
    card: ["Un programme", "partagé avec toi"],
    caption: "À ouvrir dans Pulse, sur iPhone.",
    alt: "Un programme d'entraînement partagé depuis Pulse",
  },
  en: {
    title: "A shared program",
    description: "Someone sent you a training program from Pulse. Open the link on your iPhone to add it to the app.",
    card: ["A program", "shared with you"],
    caption: "Open it in Pulse, on iPhone.",
    alt: "A training program shared from Pulse",
  },
};

/** The metadata of /p and /en/p: generic, and kept out of search engines (the pages are not in the sitemap either). */
export function sharedProgramMetadata(locale: Locale): Metadata {
  const { title, description } = SHARED_PROGRAM_META[locale];
  const other: Locale = locale === "fr" ? "en" : "fr";
  const shared = { title: `${title} | Pulse`, description };
  return {
    title,
    description,
    robots: { index: false, follow: true },
    alternates: { canonical: SHARED_PROGRAM_PATH[locale], languages: { fr: SHARED_PROGRAM_PATH.fr, en: SHARED_PROGRAM_PATH.en } },
    // Sharing the page carries its own title and URL, not the home page's inherited from the layout.
    openGraph: {
      type: "website",
      siteName: "Pulse",
      locale: OG_LOCALE[locale],
      alternateLocale: [OG_LOCALE[other]],
      url: SHARED_PROGRAM_PATH[locale],
      ...shared,
    },
    twitter: { card: "summary_large_image", ...shared },
  };
}
