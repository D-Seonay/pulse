import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const vfc: Guide = {
  slug: "vfc-variabilite-cardiaque",
  title: "VFC : lire sa variabilité cardiaque sur Apple Watch pour savoir si on a récupéré",
  metaTitle: "VFC Apple Watch : lire sa variabilité cardiaque",
  description:
    "La VFC mesure les petites variations entre deux battements. Ce que vaut le chiffre de ton Apple Watch, pourquoi le comparer à ta normale et quoi en faire.",
  answer:
    "La VFC (variabilité de la fréquence cardiaque) mesure à quel point l'intervalle entre deux battements varie. Plus elle est haute par rapport à ta propre normale, mieux tu as en général récupéré. Ne la compare pas à celle des autres : seule ta tendance compte, sur plusieurs jours.",
  ogTitle: ["Ta VFC, et ce", "qu'elle dit de toi."],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 7,
  sections: [
    {
      id: "definition",
      title: "Ce que mesure la VFC",
      content: (
        <>
          <p>
            Ton cœur ne bat pas comme un métronome. À 60 battements par minute, l&apos;écart entre deux battements n&apos;est
            pas toujours d&apos;une seconde : il varie de quelques dizaines de millisecondes. C&apos;est cette variation que
            mesure la VFC.
          </p>
          <p>
            Elle reflète l&apos;équilibre de ton système nerveux autonome. Quand le corps est au repos et récupère, le frein
            du système parasympathique domine et la variabilité monte. Quand il est sous tension (fatigue, maladie qui
            commence, stress, alcool, nuit courte), elle baisse.
          </p>
        </>
      ),
    },
    {
      id: "apple-watch",
      title: "Le chiffre de l'Apple Watch : la SDNN",
      content: (
        <>
          <p>
            L&apos;Apple Watch mesure la VFC en arrière-plan, à plusieurs moments de la journée et de la nuit, et
            l&apos;enregistre dans l&apos;app Santé en millisecondes. Elle utilise une méthode de calcul appelée{" "}
            <strong>SDNN</strong>.
          </p>
          <p>
            Beaucoup d&apos;autres appareils (bagues, bracelets, ceintures) donnent la <strong>RMSSD</strong>, souvent
            mesurée pendant le sommeil profond. Les deux suivent les mêmes tendances, mais les chiffres ne se comparent pas
            : 45 ms sur une Apple Watch et 45 ms sur un autre appareil ne disent pas la même chose.
          </p>
          <p>
            La VFC bouge aussi avec le moment de la mesure, la position et le mouvement. Les mesures prises la nuit ou au
            réveil, au calme, sont les plus comparables d&apos;un jour à l&apos;autre.
          </p>
        </>
      ),
    },
    {
      id: "ta-normale",
      title: "Pourquoi te comparer à ta propre normale",
      content: (
        <>
          <p>
            La VFC varie énormément d&apos;une personne à l&apos;autre, selon l&apos;âge, la génétique et la condition
            physique, et elle baisse avec les années. 30 ms peut être normal pour quelqu&apos;un et bas pour un autre. Il
            n&apos;y a donc pas de « bonne » VFC universelle.
          </p>
          <p>Ce qui compte :</p>
          <ul>
            <li>
              <strong>ta ligne de base</strong>, établie sur une à deux semaines ;
            </li>
            <li>
              <strong>la tendance</strong> : les études sur les athlètes conseillent de suivre une moyenne sur 7 jours plutôt
              qu&apos;une valeur isolée ;
            </li>
            <li>
              <strong>les autres signaux</strong> : une VFC basse avec une{" "}
              <Link href="/guides/frequence-cardiaque-au-repos">fréquence cardiaque au repos</Link> plus haute que
              d&apos;habitude est un signal bien plus fiable qu&apos;une VFC basse seule.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "ce-qui-la-baisse",
      title: "Ce qui fait baisser ta VFC",
      content: (
        <ul>
          <li>
            <strong>L&apos;alcool</strong> : même une consommation modérée la fait baisser pendant les premières heures de
            sommeil, et ça se voit le lendemain matin.
          </li>
          <li>
            <strong>Une nuit courte ou agitée</strong> (voir{" "}
            <Link href="/guides/sommeil-et-musculation">sommeil et musculation</Link>).
          </li>
          <li>
            <strong>Une séance très dure</strong>, surtout tard le soir.
          </li>
          <li>
            <strong>Une maladie qui commence</strong> : la VFC baisse parfois avant les premiers symptômes.
          </li>
          <li>
            <strong>Le stress, la chaleur, la déshydratation, un repas tardif et copieux</strong>.
          </li>
        </ul>
      ),
    },
    {
      id: "entrainement",
      title: "Quoi en faire pour l'entraînement",
      content: (
        <>
          <p>
            Des études ont comparé un plan fixe à un entraînement guidé par la VFC du matin : séance dure quand la VFC est
            dans la normale ou au-dessus, séance facile quand elle baisse. Le groupe guidé par la VFC progressait autant ou
            mieux, avec moins de séances dures. En pratique :
          </p>
          <ul>
            <li>
              <strong>VFC dans ta normale ou au-dessus</strong> : la séance prévue.
            </li>
            <li>
              <strong>VFC nettement sous ta normale</strong> : allège (moins de séries, charges un peu plus basses).
            </li>
            <li>
              <strong>Plusieurs jours bas, avec une FC au repos haute</strong> : un jour de repos ou de mobilité.
            </li>
          </ul>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : la VFC compte pour la moitié du score",
    text: "Pulse lit la VFC (SDNN) que ta montre écrit dans Apple Santé et la compare à ta propre ligne de base, sur une échelle logarithmique qui lisse les écarts. Elle compte pour 50 % du score de récupération, à côté du sommeil et de la fréquence cardiaque au repos (25 % chacun). Le facteur VFC entre dès 5 nuits, et la ligne de base est complète après 14 nuits. Toute montre qui écrit la VFC dans Apple Santé convient.",
  },
  faq: [
    {
      question: "Quelle est une bonne VFC ?",
      answer:
        "Il n'y a pas de bon chiffre universel : la VFC varie beaucoup d'une personne à l'autre et baisse avec l'âge. Une bonne VFC, c'est une VFC dans ta normale ou au-dessus. Compare-toi à toi-même sur deux semaines.",
    },
    {
      question: "Pourquoi ma VFC Apple Watch est différente de celle d'une bague ou d'un bracelet ?",
      answer:
        "Parce qu'ils ne calculent pas la même chose : l'Apple Watch donne la SDNN, beaucoup d'autres appareils la RMSSD, souvent mesurée pendant le sommeil profond. Les tendances se ressemblent, mais les chiffres ne se comparent pas.",
    },
    {
      question: "Ma VFC a chuté ce matin : je dois annuler ma séance ?",
      answer:
        "Pas pour une seule mesure. Regarde si ta fréquence cardiaque au repos est aussi plus haute et si tu as mal dormi. Si tout pointe vers la fatigue, allège la séance plutôt que de l'annuler. Si ça dure plusieurs jours, prends du repos.",
    },
  ],
  sources: [
    study(
      "Task Force of the European Society of Cardiology and the North American Society of Pacing and Electrophysiology, Circulation, 1996.",
      "Heart rate variability: standards of measurement, physiological interpretation and clinical use",
    ),
    study(
      "Plews et al., Sports Medicine, 2013.",
      "Training adaptation and heart rate variability in elite endurance athletes: opening the door to effective monitoring",
    ),
    study(
      "Kiviniemi et al., European Journal of Applied Physiology, 2007.",
      "Endurance training guided individually by daily heart rate variability measurements",
    ),
    study(
      "Pietilä et al., JMIR Mental Health, 2018.",
      "Acute Effect of Alcohol Intake on Cardiovascular Autonomic Regulation During the First Hours of Sleep in a Large Real-World Sample of Finnish Employees: Observational Study",
    ),
  ],
  related: ["frequence-cardiaque-au-repos", "sommeil-et-musculation", "jours-de-repos-musculation"],
};
