import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const surchargeProgressive: Guide = {
  slug: "surcharge-progressive",
  title: "Surcharge progressive : comment augmenter ses charges en musculation",
  metaTitle: "Surcharge progressive : augmenter ses charges",
  description:
    "Pour progresser, fais un peu plus qu'avant. La double progression expliquée simplement : quand ajouter des répétitions, quand monter la charge, de combien.",
  answer:
    "Choisis une fourchette de répétitions, par exemple 8 à 12. Ajoute des répétitions d'une séance à l'autre ; quand toutes tes séries atteignent le haut de la fourchette avec une bonne technique, monte la charge du plus petit palier possible et repars du bas. C'est la double progression.",
  ogTitle: ["Un peu plus", "qu'hier."],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 6,
  sections: [
    {
      id: "principe",
      title: "Le principe",
      content: (
        <>
          <p>
            Ton corps s&apos;adapte à ce que tu lui demandes. Une fois adapté, la même séance ne lui envoie plus de raison de
            changer. Pour continuer à progresser, il faut lui en demander un peu plus, petit à petit : c&apos;est la
            surcharge progressive.
          </p>
          <p>
            « Plus » peut vouloir dire plus de charge, plus de répétitions, plus de{" "}
            <Link href="/guides/series-par-muscle-par-semaine">séries</Link>, une meilleure amplitude ou une descente plus
            contrôlée. Les deux leviers les plus simples à suivre sont les répétitions et la charge.
          </p>
        </>
      ),
    },
    {
      id: "double-progression",
      title: "La double progression, pas à pas",
      content: (
        <>
          <p>
            Prends un développé couché en 3 séries de 8 à 12 répétitions, à 60 kg. Tu ajoutes des répétitions jusqu&apos;à
            ce que toutes tes séries touchent 12, puis tu montes la charge :
          </p>
          <div className="guide-table">
            <table>
              <caption>Exemple de double progression au développé couché</caption>
              <thead>
                <tr>
                  <th scope="col">Séance</th>
                  <th scope="col">Charge</th>
                  <th scope="col">Répétitions</th>
                  <th scope="col">Ensuite</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">1</th>
                  <td>60 kg</td>
                  <td>12, 10, 9</td>
                  <td>Même charge</td>
                </tr>
                <tr>
                  <th scope="row">2</th>
                  <td>60 kg</td>
                  <td>12, 11, 10</td>
                  <td>Même charge</td>
                </tr>
                <tr>
                  <th scope="row">3</th>
                  <td>60 kg</td>
                  <td>12, 12, 12</td>
                  <td>+2,5 kg</td>
                </tr>
                <tr>
                  <th scope="row">4</th>
                  <td>62,5 kg</td>
                  <td>10, 9, 8</td>
                  <td>On remonte vers 12</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Ajouter une répétition, c&apos;est déjà progresser. La charge ne monte que quand la fourchette est remplie, ce qui
            évite de grimper trop vite et de casser la technique.
          </p>
        </>
      ),
    },
    {
      id: "combien",
      title: "De combien augmenter la charge",
      content: (
        <>
          <ul>
            <li>
              <strong>Le plus petit palier disponible</strong> : 2,5 kg au total sur une barre (1,25 kg de chaque côté), 1 à
              2 kg par haltère.
            </li>
            <li>
              <strong>Plus sur les grands mouvements du bas du corps</strong> (squat, soulevé de terre), moins sur les
              exercices d&apos;isolation (élévations latérales, curls).
            </li>
            <li>
              <strong>Un repère</strong> : les recommandations de l&apos;American College of Sports Medicine parlent de 2 à
              10 % de hausse quand tu dépasses ta fourchette.
            </li>
          </ul>
          <p>Si la technique se dégrade à la nouvelle charge, redescends : la répétition propre compte, pas le chiffre.</p>
        </>
      ),
    },
    {
      id: "reserve",
      title: "Garder des répétitions en réserve",
      content: (
        <>
          <p>
            Tu n&apos;as pas besoin d&apos;aller à l&apos;échec sur chaque série. Les études récentes montrent que
            s&apos;arrêter près de l&apos;échec donne des gains comparables, avec moins de fatigue. Pour le mesurer, on parle
            de répétitions en réserve ou de RPE (l&apos;effort perçu, sur 10) :
          </p>
          <ul>
            <li>
              <strong>RPE 10</strong> : impossible de faire une répétition de plus.
            </li>
            <li>
              <strong>RPE 9</strong> : il en restait une.
            </li>
            <li>
              <strong>RPE 8</strong> : il en restait deux. C&apos;est une bonne zone pour la plupart des séries.
            </li>
            <li>
              <strong>RPE 7 ou moins</strong> : la série était facile, la charge peut monter plus vite.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "plateau",
      title: "Quand ça bloque",
      content: (
        <>
          <p>Si un exercice n&apos;avance plus depuis trois ou quatre semaines :</p>
          <ul>
            <li>
              vérifie d&apos;abord ta récupération : <Link href="/guides/sommeil-et-musculation">ton sommeil</Link>, tes
              protéines (autour de 1,6 g par kilo et par jour) et tes{" "}
              <Link href="/guides/jours-de-repos-musculation">jours de repos</Link> ;
            </li>
            <li>baisse la charge d&apos;environ 10 % et remonte en double progression ;</li>
            <li>ou change de variante quelques semaines (haltères au lieu de la barre, prise différente) ;</li>
            <li>et ne monte pas la charge les jours où tu as mal dormi ou où tu te sens vidé.</li>
          </ul>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : la double progression, série par série",
    text: "Pulse compare chaque série à la même série de la dernière fois et propose la charge et les répétitions du jour. Après une hausse, il recalcule les répétitions qui équivalent à ce que tu faisais avant : 80 kg × 12 devient 82,5 kg × 10. Une série facile (RPE 7 ou moins) le fait monter plus vite ; une série très dure au haut de la fourchette lui fait garder la charge une fois, pour confirmer. La charge ne monte que les jours où ta récupération est normale ou optimale, et Pulse repère un exercice qui plafonne.",
  },
  faq: [
    {
      question: "Faut-il augmenter la charge à chaque séance ?",
      answer:
        "Non. Ajouter une répétition, c'est déjà progresser. La charge monte quand toutes tes séries atteignent le haut de ta fourchette : selon l'exercice, ça peut prendre une ou plusieurs séances.",
    },
    {
      question: "Faut-il aller à l'échec sur chaque série ?",
      answer:
        "Non. S'arrêter à une à trois répétitions de l'échec donne l'essentiel des gains, avec moins de fatigue et moins de risque de casser la technique.",
    },
    {
      question: "Je stagne depuis des semaines, que faire ?",
      answer:
        "Vérifie d'abord ton sommeil, tes protéines et tes jours de repos. Puis baisse la charge d'environ 10 % et remonte progressivement, ou change de variante de l'exercice pendant quelques semaines.",
    },
  ],
  sources: [
    study(
      "American College of Sports Medicine, Medicine & Science in Sports & Exercise, 2009.",
      "American College of Sports Medicine position stand. Progression models in resistance training for healthy adults",
    ),
    study(
      "Zourdos et al., Journal of Strength and Conditioning Research, 2016.",
      "Novel Resistance Training-Specific Rating of Perceived Exertion Scale Measuring Repetitions in Reserve",
    ),
    study(
      "Refalo et al., Sports Medicine, 2023.",
      "Influence of Resistance Training Proximity-to-Failure on Skeletal Muscle Hypertrophy: A Systematic Review with Meta-analysis",
    ),
    study(
      "Morton et al., British Journal of Sports Medicine, 2018.",
      "A systematic review, meta-analysis and meta-regression of the effect of protein supplementation on resistance training-induced gains in muscle mass and strength in healthy adults",
    ),
  ],
  related: ["series-par-muscle-par-semaine", "jours-de-repos-musculation", "courbatures-entrainement"],
};
