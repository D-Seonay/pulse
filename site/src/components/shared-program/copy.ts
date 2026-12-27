import type { Locale } from "@/lib/i18n";

/**
 * The words of the page of a shared program (/p, /en/p), around what the link carries. The words of the program
 * itself (volumes, runs, weekdays) are in lib/shared-program/text.ts, which follows the app.
 */
export const SHARED_PROGRAM_COPY: Record<
  Locale,
  {
    heading: string;
    /** The name of a program, of a day and of an exercise the link does not name, or names in a way unknown here. */
    receivedProgram: string;
    workout: string;
    otherExercise: string;
    noExercises: string;
    afterInstall: string;
    openInApp: string;
    nothingOpens: string;
    inTheLink: string;
    /** What the page says of a link it cannot show. */
    newer: string;
    unreadable: string;
    unsupported: string;
    /** Monday to Sunday, for the drawing of the week. */
    weekdayInitials: readonly [string, string, string, string, string, string, string];
  }
> = {
  fr: {
    heading: "Un programme partagé avec toi",
    receivedProgram: "Programme reçu",
    workout: "Séance",
    otherExercise: "Autre exercice",
    noExercises: "Aucun exercice",
    afterInstall: "Après l'installation, touche à nouveau le lien reçu pour ajouter ce programme.",
    openInApp: "J'ai déjà Pulse : ouvrir le programme",
    nothingOpens: "Rien ne s'ouvre ? Mets Pulse à jour.",
    inTheLink: "Ce programme est écrit dans le lien lui-même. Pulse ne le reçoit pas et ne le garde nulle part.",
    newer:
      "Ce programme vient d'une version plus récente de Pulse : cette page ne sait pas encore l'afficher. Ouvre-le dans l'app.",
    unreadable: "Ce lien est incomplet. Demande à la personne qui te l'a envoyé de le partager à nouveau depuis Pulse.",
    unsupported: "Ce navigateur ne peut pas afficher le programme. Ouvre ce lien sur ton iPhone.",
    weekdayInitials: ["L", "M", "M", "J", "V", "S", "D"],
  },
  en: {
    heading: "A program shared with you",
    receivedProgram: "Received program",
    workout: "Workout",
    otherExercise: "Other exercise",
    noExercises: "No exercises",
    afterInstall: "After installing, tap the link you received again to add this program.",
    openInApp: "I already have Pulse: open the program",
    nothingOpens: "Nothing opens? Update Pulse.",
    inTheLink: "This program is written in the link itself. Pulse does not receive it and does not keep it anywhere.",
    newer: "This program comes from a newer version of Pulse: this page cannot show it yet. Open it in the app.",
    unreadable: "This link is incomplete. Ask the person who sent it to share it again from Pulse.",
    unsupported: "This browser cannot show the program. Open this link on your iPhone.",
    weekdayInitials: ["M", "T", "W", "T", "F", "S", "S"],
  },
};
