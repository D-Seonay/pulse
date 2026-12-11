import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const fcRepos: Guide = {
  slug: "frequence-cardiaque-au-repos",
  title: "Fréquence cardiaque au repos : ce qu'elle dit de ta récupération",
  metaTitle: "Fréquence cardiaque au repos et récupération",
  description:
    "Ta fréquence cardiaque au repos monte quand tu es fatigué, malade ou après une soirée arrosée. Comment la suivre, ce qui la fait varier et quand lever le pied.",
  answer:
    "La fréquence cardiaque au repos est l'un des signaux de fatigue les plus simples. Quelques battements de plus que ta normale, plusieurs matins de suite, disent souvent que tu récupères mal, que tu couves quelque chose ou que ta soirée a pesé. Compare-la à ta moyenne, pas aux chiffres des autres.",
  ogTitle: ["Ton cœur au repos", "en dit long."],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 5,
  sections: [
    {
      id: "definition",
      title: "Ce qu'est la fréquence cardiaque au repos",
      content: (
        <>
          <p>
            C&apos;est le nombre de battements par minute quand tu es complètement au calme. Chez l&apos;adulte, on parle en
            général de 60 à 100 battements par minute, et souvent moins chez les personnes entraînées en endurance : leur
            cœur, plus efficace, envoie plus de sang à chaque battement.
          </p>
          <p>
            D&apos;un jour à l&apos;autre, elle bouge de quelques battements. Ce sont ces variations, comparées à ta propre
            moyenne, qui renseignent sur ta récupération.
          </p>
        </>
      ),
    },
    {
      id: "mesurer",
      title: "Comment la mesurer",
      content: (
        <>
          <ul>
            <li>
              <strong>À la main</strong> : le matin au réveil, encore allongé, avant le café. Compte tes pulsations au
              poignet ou au cou pendant 30 secondes et multiplie par deux.
            </li>
            <li>
              <strong>Avec une montre</strong> : l&apos;Apple Watch l&apos;estime chaque jour à partir des mesures prises
              quand tu es immobile, et l&apos;écrit dans l&apos;app Santé. D&apos;autres montres font de même.
            </li>
          </ul>
          <p>Quelle que soit la méthode, garde la même : les chiffres de deux méthodes différentes ne se comparent pas.</p>
        </>
      ),
    },
    {
      id: "ce-qui-la-monte",
      title: "Ce qui la fait monter",
      content: (
        <ul>
          <li>
            <strong>La fatigue d&apos;entraînement</strong>, quand les séances dures s&apos;enchaînent sans assez de repos.
          </li>
          <li>
            <strong>Une nuit courte ou agitée</strong>.
          </li>
          <li>
            <strong>L&apos;alcool</strong> : il accélère le cœur pendant la nuit, et ça se voit le lendemain matin.
          </li>
          <li>
            <strong>Une infection qui commence</strong>, avant même la fièvre ou les premiers symptômes.
          </li>
          <li>
            <strong>La chaleur, la déshydratation, le stress, un repas tardif ou de la caféine en fin de journée</strong>.
          </li>
        </ul>
      ),
    },
    {
      id: "ecart",
      title: "À partir de quel écart lever le pied",
      content: (
        <>
          <p>Un repère simple, à adapter à toi :</p>
          <ul>
            <li>
              <strong>1 à 3 battements au-dessus de ta moyenne</strong> sur un seul matin : du bruit, rien à changer.
            </li>
            <li>
              <strong>5 battements ou plus</strong>, deux matins de suite ou plus : allège tes séances, dors plus, regarde ce
              qui a changé dans tes soirées.
            </li>
            <li>
              <strong>Une hausse nette avec des signes de maladie</strong> (gorge, fièvre, courbatures sans séance) : pas de
              séance dure tant que ça ne redescend pas.
            </li>
          </ul>
          <p>
            Une fréquence au repos durablement au-dessus de 100, ou très basse avec des malaises, un essoufflement ou une
            douleur dans la poitrine, demande un avis médical.
          </p>
        </>
      ),
    },
    {
      id: "avec-la-vfc",
      title: "À lire avec la VFC",
      content: (
        <p>
          La fréquence au repos et la{" "}
          <Link href="/guides/vfc-variabilite-cardiaque">variabilité cardiaque (VFC)</Link> reflètent toutes deux l&apos;état
          de ton système nerveux. Une fréquence au repos qui monte pendant que la VFC baisse est un signal fort de fatigue.
          L&apos;une sans l&apos;autre, c&apos;est souvent passager. Ajoute ta nuit, et tu as les trois signaux que suivent la
          plupart des outils de récupération (voir aussi{" "}
          <Link href="/guides/jours-de-repos-musculation">les signes qu&apos;il te faut plus de repos</Link>).
        </p>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : 25 % du score",
    text: "Pulse lit la fréquence cardiaque au repos que ta montre écrit dans Apple Santé et la compare à ta ligne de base. À ta normale ou en dessous, ce facteur est au maximum ; chaque battement au-dessus lui retire des points, et à 7 battements de plus il est déjà sous la moitié. Elle compte pour 25 % du score de récupération, avec le sommeil (25 %) et la VFC (50 %).",
  },
  faq: [
    {
      question: "Quelle est une fréquence cardiaque au repos normale ?",
      answer:
        "Chez l'adulte, on parle en général de 60 à 100 battements par minute, et souvent moins chez les sportifs d'endurance. Pour suivre ta récupération, ta propre moyenne compte plus que ces repères.",
    },
    {
      question: "Pourquoi ma fréquence cardiaque au repos est plus haute après avoir bu ?",
      answer:
        "L'alcool accélère le cœur pendant la nuit et freine la récupération du système nerveux. Même une consommation modérée peut se voir le lendemain matin, sur la fréquence au repos comme sur la VFC.",
    },
    {
      question: "Ma fréquence cardiaque au repos baisse depuis des semaines : c'est normal ?",
      answer:
        "Si tu t'entraînes régulièrement en endurance, oui : c'est un signe d'adaptation du cœur. Si elle baisse fortement sans raison, ou avec des malaises ou un essoufflement, parles-en à un médecin.",
    },
  ],
  sources: [
    study(
      "Buchheit, Frontiers in Physiology, 2014.",
      "Monitoring training status with HR measures: do all roads lead to Rome?",
    ),
    study(
      "Pietilä et al., JMIR Mental Health, 2018.",
      "Acute Effect of Alcohol Intake on Cardiovascular Autonomic Regulation During the First Hours of Sleep in a Large Real-World Sample of Finnish Employees: Observational Study",
    ),
  ],
  related: ["vfc-variabilite-cardiaque", "sommeil-et-musculation", "jours-de-repos-musculation"],
};
