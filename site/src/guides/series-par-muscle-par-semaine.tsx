import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const seriesParMuscle: Guide = {
  key: "setsPerMuscle",
  locale: "fr",
  slug: "series-par-muscle-par-semaine",
  title: "Combien de séries par muscle et par semaine pour prendre du muscle ?",
  metaTitle: "Combien de séries par muscle par semaine ?",
  description:
    "Le repère des études : 10 à 20 séries par muscle et par semaine. Comment compter tes séries, les répartir dans la semaine et savoir quand en ajouter.",
  answer:
    "Pour la plupart des gens, 10 à 20 séries difficiles par muscle et par semaine, réparties sur au moins deux séances. Commence en bas de la fourchette, et n'ajoute des séries que si tu ne progresses plus alors que tu récupères bien.",
  ogTitle: ["Combien de séries", "par muscle ?"],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 6,
  sections: [
    {
      id: "repere",
      title: "Le repère : 10 à 20 séries par semaine",
      content: (
        <>
          <p>
            Le volume d&apos;entraînement, c&apos;est le nombre de séries difficiles qu&apos;un muscle reçoit dans la semaine.
            C&apos;est l&apos;un des leviers les mieux étudiés pour prendre du muscle. Une méta-analyse de 2017, qui regroupe
            les études sur le sujet, trouve une relation claire : plus de séries donnent en moyenne plus de muscle, et les
            programmes à 10 séries ou plus par semaine font mieux que ceux à moins de 5.
          </p>
          <p>
            Le gain ne grimpe pas à l&apos;infini. Entre 10 et 20 séries, la plupart des gens progressent bien. Au-delà, le
            bénéfice devient incertain alors que la fatigue, elle, continue de monter. D&apos;où le repère qu&apos;on retrouve
            chez la plupart des entraîneurs : <strong>10 à 20 séries par muscle et par semaine</strong>.
          </p>
          <p>
            Si tu débutes, tu n&apos;as pas besoin d&apos;autant. Les premiers mois, 6 à 10 séries par muscle suffisent à
            progresser vite, parce que tout stimulus est nouveau pour ton corps. Monte le volume quand la progression ralentit.
          </p>
        </>
      ),
    },
    {
      id: "compter",
      title: "Ce qui compte comme une série",
      content: (
        <>
          <p>Toutes les séries ne se valent pas. Pour ce décompte, une série compte quand :</p>
          <ul>
            <li>
              c&apos;est une <strong>série de travail</strong> : les séries d&apos;échauffement ne comptent pas ;
            </li>
            <li>
              elle est faite <strong>près de l&apos;échec</strong>, à une à trois répétitions de ne plus pouvoir en faire une
              de plus (voir le guide sur la{" "}
              <Link href="/guides/surcharge-progressive">surcharge progressive</Link>) ;
            </li>
            <li>
              le muscle est <strong>vraiment sollicité</strong> par l&apos;exercice.
            </li>
          </ul>
          <p>
            Ce dernier point demande un peu de méthode. Un développé couché fait travailler surtout les pectoraux, mais aussi
            les triceps et l&apos;avant des épaules. Une convention simple : compte une série entière pour le muscle principal
            et une demi-série pour les muscles qui aident. Trois séries de développé couché font donc 3 séries de pectoraux et
            1,5 série de triceps.
          </p>
        </>
      ),
    },
    {
      id: "repartir",
      title: "Répartir ses séries dans la semaine",
      content: (
        <>
          <p>
            À volume égal, entraîner un muscle une ou trois fois par semaine donne des résultats proches. Mais répartir aide
            dans les faits : 16 séries de pectoraux en une seule séance, c&apos;est trop pour que les dernières soient de
            bonne qualité. Beaucoup d&apos;entraîneurs plafonnent autour de 8 à 10 séries par muscle et par séance, et
            préfèrent toucher chaque muscle au moins deux fois par semaine.
          </p>
          <div className="guide-table">
            <table>
              <caption>Exemple : un programme haut du corps / bas du corps sur 4 jours</caption>
              <thead>
                <tr>
                  <th scope="col">Muscle</th>
                  <th scope="col">Séances par semaine</th>
                  <th scope="col">Séries par séance</th>
                  <th scope="col">Total</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Pectoraux</th>
                  <td>2</td>
                  <td>6</td>
                  <td>12</td>
                </tr>
                <tr>
                  <th scope="row">Dos</th>
                  <td>2</td>
                  <td>7</td>
                  <td>14</td>
                </tr>
                <tr>
                  <th scope="row">Quadriceps</th>
                  <td>2</td>
                  <td>6</td>
                  <td>12</td>
                </tr>
                <tr>
                  <th scope="row">Ischios-jambiers</th>
                  <td>2</td>
                  <td>5</td>
                  <td>10</td>
                </tr>
                <tr>
                  <th scope="row">Épaules (côté)</th>
                  <td>2</td>
                  <td>4</td>
                  <td>8 + l&apos;aide des développés</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Laisse environ 48 heures entre deux séances dures d&apos;un même muscle. Le guide{" "}
            <Link href="/guides/jours-de-repos-musculation">combien de jours de repos entre deux séances</Link> donne des
            exemples de semaines complètes.
          </p>
        </>
      ),
    },
    {
      id: "ajuster",
      title: "Quand ajouter des séries, et quand en retirer",
      content: (
        <>
          <p>
            Le bon volume est celui dont tu récupères et qui te fait progresser. Il change d&apos;une personne à l&apos;autre,
            et chez toi d&apos;une période à l&apos;autre.
          </p>
          <ul>
            <li>
              <strong>Ajoute deux séries par semaine</strong> au muscle concerné si tes charges et tes répétitions
              n&apos;avancent plus depuis trois ou quatre semaines, alors que tu dors bien et que tu récupères d&apos;une
              séance à l&apos;autre.
            </li>
            <li>
              <strong>Retire environ un tiers des séries</strong> pendant une semaine si tes performances baissent, si tes
              courbatures traînent plus de trois jours ou si tes nuits se dégradent.
            </li>
          </ul>
          <p>
            Ajouter du volume pour compenser une mauvaise récupération est l&apos;erreur la plus courante. Si tu dors six
            heures, des séries en plus ne t&apos;aideront pas : le{" "}
            <Link href="/guides/sommeil-et-musculation">sommeil</Link> d&apos;abord.
          </p>
        </>
      ),
    },
    {
      id: "erreurs",
      title: "Les erreurs fréquentes",
      content: (
        <ul>
          <li>Compter les séries d&apos;échauffement ou les séries faites très loin de l&apos;échec.</li>
          <li>Donner 25 séries aux bras et 6 aux jambes : regarde le total de chaque muscle, pas de la séance.</li>
          <li>Changer de programme toutes les deux semaines : le volume ne se juge que sur plusieurs semaines.</li>
          <li>Oublier les muscles qui aident : les triceps travaillent déjà dans tous tes développés.</li>
        </ul>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : tes séries de la semaine, muscle par muscle",
    text: "La page de chaque muscle montre tes séries des 7 derniers jours face au repère de 10 à 20, et les exercices où il travaille en principal ou en aide. Les jours où ta récupération est basse, Pulse retire environ 20 % des séries de la séance plutôt que de te laisser forcer.",
  },
  faq: [
    {
      question: "Les séries d'échauffement comptent-elles ?",
      answer:
        "Non. Seules les séries de travail, faites près de l'échec (à une à trois répétitions de ne plus pouvoir), comptent dans les 10 à 20 séries par semaine.",
    },
    {
      question: "Un débutant doit-il faire plus de séries ?",
      answer:
        "Non, plutôt moins. Les premiers mois, 6 à 10 séries par muscle et par semaine suffisent à progresser. Monte le volume quand la progression ralentit.",
    },
    {
      question: "Plus de 20 séries par semaine, c'est mieux ?",
      answer:
        "Pas forcément. Au-delà de 20 séries, le gain devient incertain alors que la fatigue continue de monter. Pour la plupart des gens, mieux vaut des séries de qualité dans la fourchette que du volume en plus.",
    },
  ],
  sources: [
    study(
      "Schoenfeld, Ogborn et Krieger, Journal of Sports Sciences, 2017.",
      "Dose-response relationship between weekly resistance training volume and increases in muscle mass: A systematic review and meta-analysis",
    ),
    study(
      "Schoenfeld, Ogborn et Krieger, Sports Medicine, 2016.",
      "Effects of Resistance Training Frequency on Measures of Muscle Hypertrophy: A Systematic Review and Meta-Analysis",
    ),
    study(
      "Schoenfeld, Grgic et Krieger, Journal of Sports Sciences, 2019.",
      "How many times per week should a muscle be trained to maximize muscle hypertrophy? A systematic review and meta-analysis of studies examining the effects of resistance training frequency",
    ),
  ],
  related: ["progressiveOverload", "restDays", "soreness"],
};
