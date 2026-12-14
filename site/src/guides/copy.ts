import type { Locale } from "@/lib/i18n";

/** Les textes d'interface des pages guides, dans chaque langue. */
export const GUIDE_COPY: Record<
  Locale,
  {
    home: string;
    guides: string;
    breadcrumb: string;
    updated: string;
    minutes: (minutes: number) => string;
    publisher: string;
    shortAnswer: string;
    contents: string;
    app: string;
    appFacts: string;
    tryScore: string;
    faq: string;
    sources: string;
    disclaimer: string;
    readNext: string;
    allGuides: string;
    index: { title: string; metaTitle: string; description: string; lead: string };
    teaser: { title: string; lead: string; all: (count: number) => string };
  }
> = {
  fr: {
    home: "Accueil",
    guides: "Guides",
    breadcrumb: "Fil d'Ariane",
    updated: "Mis à jour le",
    minutes: (minutes) => `${minutes} min de lecture`,
    publisher: "Seonay Studio",
    shortAnswer: "L'essentiel",
    contents: "Sommaire",
    app: "Pulse, l'app",
    appFacts: "Gratuit, sans compte, sans abonnement. iPhone, iOS 26 ou plus récent.",
    tryScore: "Essayer le score en direct",
    faq: "Questions fréquentes",
    sources: "Sources",
    disclaimer:
      "Ce guide donne des repères d'entraînement, pas un avis médical. En cas de douleur, de maladie ou de doute, demande l'avis d'un médecin. Pulse n'est pas un dispositif médical.",
    readNext: "À lire ensuite",
    allGuides: "Tous les guides",
    index: {
      title: "Récupérer, puis progresser.",
      metaTitle: "Guides récupération et musculation",
      description:
        "Sommeil, VFC, fréquence cardiaque au repos, courbatures, séries par muscle, surcharge progressive : des guides courts et sourcés pour mieux récupérer.",
      lead: "Des guides courts et sourcés sur ce qui fait progresser en musculation : le sommeil, la variabilité cardiaque, la fréquence cardiaque au repos, le repos, les courbatures, le volume et la surcharge progressive.",
    },
    teaser: {
      title: "Comprendre ce que mesure ta montre.",
      lead: "Sommeil, VFC, fréquence cardiaque au repos, volume d'entraînement : des guides courts et sourcés.",
      all: (count) => `Les ${count} guides`,
    },
  },
  en: {
    home: "Home",
    guides: "Guides",
    breadcrumb: "Breadcrumb",
    updated: "Updated",
    minutes: (minutes) => `${minutes} min read`,
    publisher: "Seonay Studio",
    shortAnswer: "The short answer",
    contents: "Contents",
    app: "Pulse, the app",
    appFacts: "Free, no account, no subscription. iPhone, iOS 26 or later.",
    tryScore: "Try the live score",
    faq: "Frequently asked questions",
    sources: "Sources",
    disclaimer:
      "This guide gives training guidelines, not medical advice. If you are in pain, ill or unsure, ask a doctor. Pulse is not a medical device.",
    readNext: "Read next",
    allGuides: "All guides",
    index: {
      title: "Recover, then progress.",
      metaTitle: "Recovery and strength training guides",
      description:
        "Sleep, HRV, resting heart rate, soreness, sets per muscle, progressive overload: short guides, backed by research, to recover better and keep progressing.",
      lead: "Short guides, backed by research, on what makes you progress in the gym: sleep, heart rate variability, resting heart rate, rest days, soreness, volume and progressive overload.",
    },
    teaser: {
      title: "Understand what your watch measures.",
      lead: "Sleep, HRV, resting heart rate, training volume: short guides, backed by research.",
      all: (count) => `All ${count} guides`,
    },
  },
};
