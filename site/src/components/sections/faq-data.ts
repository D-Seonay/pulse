/**
 * The questions of the FAQ. Answers are short and come from the support page
 * (docs/support/index.html) and the store sheet (docs/app-store/fiche.md): each
 * sentence has to stay true for the published build.
 */
import type { Locale } from "@/lib/i18n";

export type FaqEntry = {
  id: string;
  question: string;
  answer: string;
};

export const FAQ: FaqEntry[] = [
  {
    id: "pas-de-score",
    question: "Pourquoi je n'ai pas de score ?",
    answer:
      "Pulse calcule ton score avec trois mesures lues dans Apple Santé : le sommeil, la variabilité cardiaque (VFC) et la fréquence cardiaque au repos. Il lui en faut au moins deux. Vérifie que Pulse a accès à ces données dans l'app Santé et porte ta montre pour dormir. Sinon, un check-in de trois questions te donne un score estimé.",
  },
  {
    id: "autre-montre",
    question: "Ma montre n'est pas une Apple Watch, ça marche ?",
    answer:
      "Pulse ne parle pas à ta montre : il lit ce qu'elle écrit dans Apple Santé. Si elle y enregistre ton sommeil, ta VFC et ta fréquence cardiaque au repos, Pulse peut les utiliser. La VFC est lue sous sa forme SDNN : avec une autre mesure, le score s'appuie sur le reste ou sur le check-in.",
  },
  {
    id: "calibration",
    question: "Combien de temps dure la calibration ?",
    answer:
      "Pulse construit ta ligne de base de VFC sur tes 14 dernières nuits. Le facteur VFC peut entrer dans ton score dès 5 nuits, la ligne de base est complète à 14. Jusque-là, l'app affiche « En calibration ». Les hausses de charge restent proposées les jours où ta récupération est normale ou optimale.",
  },
  {
    id: "course",
    question: "Faut-il une montre pour courir avec Pulse ?",
    answer:
      "Non. La course se mesure avec le GPS de ton iPhone, même écran verrouillé. Pulse n'utilise ta position que pendant une course que tu as lancée, et le tracé reste sur ton iPhone, dans ton iCloud privé et dans Apple Santé. Si tu refuses la localisation, seul le temps est enregistré.",
  },
  {
    id: "photos",
    question: "Qui voit mes photos ?",
    answer:
      "Toi seul. Les photos de séance se synchronisent dans ton iCloud privé. Les photos de corps ne quittent jamais ton iPhone : elles ne vont ni dans iCloud, ni dans la sauvegarde, ni dans l'export général, et Face ID les protège.",
  },
  {
    id: "android",
    question: "Pulse existe-t-il sur Android ?",
    answer:
      "Non. Pulse n'existe que sur iPhone : il lit tes données dans Apple Santé. L'app est en français et en anglais.",
  },
  {
    id: "prix",
    question: "Combien ça coûte ?",
    answer: "Rien. Pulse est gratuit, sans compte, sans publicité et sans achat intégré.",
  },
  {
    id: "medical",
    question: "Pulse est-il un dispositif médical ?",
    answer:
      "Non. Pulse ne diagnostique rien. Le score et les ajustements sont des repères d'entraînement, pas un avis médical. Au moindre doute sur ta santé, parle à un professionnel.",
  },
  {
    id: "donnees",
    question: "Où vont mes données ?",
    answer:
      "Aucun serveur ne reçoit tes données de santé. Les valeurs lues dans Apple Santé restent sur ton iPhone, et dans sa sauvegarde si tu l'as activée. Ce que tu saisis et ce que Pulse calcule se synchronise dans ton iCloud privé. Le seul envoi au développeur est une mesure d'audience anonyme (les écrans ouverts et les fonctions utilisées), que tu peux couper dans les Paramètres. Tu peux tout exporter en JSON ou CSV, ou tout supprimer, depuis Profil, Mes données.",
  },
];

/**
 * The same questions in English, with the same identifiers and in the same order, in the words of the English
 * App Store listing (docs/app-store/fiche.md, §5 bis) and of the app in English.
 */
export const FAQ_EN: FaqEntry[] = [
  {
    id: "pas-de-score",
    question: "Why don't I have a score?",
    answer:
      "Pulse works out your score from three measurements read from Apple Health: sleep, heart rate variability (HRV) and resting heart rate. It needs at least two. Check that Pulse can access this data in the Health app, and wear your watch to bed. Otherwise, a three-question check-in gives you an estimated score.",
  },
  {
    id: "autre-montre",
    question: "My watch isn't an Apple Watch. Does it work?",
    answer:
      "Pulse doesn't talk to your watch: it reads what the watch writes to Apple Health. If it records your sleep, HRV and resting heart rate there, Pulse can use them. HRV is read as SDNN: with another measure, the score relies on the rest or on the check-in.",
  },
  {
    id: "calibration",
    question: "How long does calibration take?",
    answer:
      "Pulse builds your HRV baseline over your last 14 nights. HRV can count in your score from 5 nights, and the baseline is complete at 14. Until then, the app shows “Calibrating”. Weight increases are still suggested on days when your recovery is normal or optimal.",
  },
  {
    id: "course",
    question: "Do I need a watch to run with Pulse?",
    answer:
      "No. Runs are measured with your iPhone's GPS, even with the screen locked. Pulse only uses your location during a run you started, and the route stays on your iPhone, in your private iCloud and in Apple Health. If you decline location access, only the time is recorded.",
  },
  {
    id: "photos",
    question: "Who can see my photos?",
    answer:
      "Only you. Workout photos sync to your private iCloud. Body photos never leave your iPhone: they don't go to iCloud, to the backup or into the general export, and they lock with Face ID.",
  },
  {
    id: "android",
    question: "Is Pulse available on Android?",
    answer:
      "No. Pulse is only on iPhone: it reads your data from Apple Health. The app is available in English and French.",
  },
  {
    id: "prix",
    question: "How much does it cost?",
    answer: "Nothing. Pulse is free, with no account, no ads and no in-app purchases.",
  },
  {
    id: "medical",
    question: "Is Pulse a medical device?",
    answer:
      "No. Pulse doesn't diagnose anything. The score and adjustments are training guidance, not medical advice. If you have any doubt about your health, talk to a professional.",
  },
  {
    id: "donnees",
    question: "Where does my data go?",
    answer:
      "No server receives your health data. The values read from Apple Health stay on your iPhone, and in its backup if you turned it on. What you enter and what Pulse calculates syncs to your private iCloud. The only thing the app sends to the developer is anonymous audience measurement (the screens opened and the features used), which you can turn off in Settings. You can export everything as JSON or CSV, or delete everything, from Profile, My data.",
  },
];

const FAQ_BY_LOCALE: Record<Locale, FaqEntry[]> = { fr: FAQ, en: FAQ_EN };

export const faqFor = (locale: Locale): FaqEntry[] => FAQ_BY_LOCALE[locale];
