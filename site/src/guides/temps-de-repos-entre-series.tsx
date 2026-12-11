import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const reposEntreSeries: Guide = {
  key: "restBetweenSets",
  locale: "fr",
  slug: "temps-de-repos-entre-series",
  title: "Combien de temps de repos entre les séries en musculation ?",
  metaTitle: "Temps de repos entre les séries : combien ?",
  description:
    "2 à 3 minutes sur les gros exercices, 1 à 2 minutes sur les petits : les repères des études pour le temps de repos entre les séries, selon ton objectif.",
  answer:
    "Repose-toi 2 à 3 minutes entre deux séries d'un gros exercice (squat, développé couché, rowing), 1 à 2 minutes sur un petit exercice (curl, élévations latérales). Pour la force pure, va jusqu'à 3 à 5 minutes. Le bon repos, c'est celui qui te laisse refaire presque autant de répétitions à la série suivante.",
  ogTitle: ["Combien de temps", "entre les séries ?"],
  published: "2026-12-12",
  updated: "2026-12-12",
  minutes: 6,
  sections: [
    {
      id: "a-quoi-sert-le-repos",
      title: "À quoi sert le repos entre deux séries",
      content: (
        <>
          <p>
            Une série lourde vide une partie de l&apos;énergie rapide du muscle et fatigue le système nerveux. Le repos sert à
            recharger tout ça avant la série suivante. Cette énergie revient en quelques minutes : plus tu attends, plus la
            série d&apos;après ressemble à la première.
          </p>
          <p>
            C&apos;est là que tout se joue. Avec un repos trop court, tu refais moins de répétitions, ou tu dois baisser la
            charge. Sur trois ou quatre séries, ça fait beaucoup de travail en moins pour le muscle. Avec un repos trop long,
            tu ne perds pas de muscle, mais ta séance s&apos;étire sans rien t&apos;apporter de plus.
          </p>
        </>
      ),
    },
    {
      id: "etudes",
      title: "Ce que disent les études",
      content: (
        <>
          <p>
            Pendant longtemps, on a conseillé des repos courts (30 à 60 secondes) pour prendre du muscle, en pensant que la
            fatigue accumulée aidait. Les études récentes vont plutôt dans l&apos;autre sens.
          </p>
          <p>
            En 2016, une équipe a suivi pendant huit semaines 21 hommes déjà entraînés, avec le même programme mais deux temps
            de repos : 1 minute ou 3 minutes. Le groupe à 3 minutes a gagné plus de force au squat et au développé couché, et
            plus de muscle à l&apos;avant des cuisses. L&apos;explication la plus simple : avec plus de repos, on refait plus de
            répétitions à chaque série, donc plus de travail sur la séance.
          </p>
          <p>
            Deux revues, qui rassemblent les études sur le sujet, nuancent un peu :
          </p>
          <ul>
            <li>
              <strong>pour la prise de muscle</strong>, la durée du repos change peu le résultat chez les débutants, et les
              repos plus longs semblent un peu mieux chez les pratiquants entraînés ;
            </li>
            <li>
              <strong>pour la force</strong>, on progresse même avec des repos courts, mais au-delà de 2 minutes les gains sont
              plus grands chez ceux qui s&apos;entraînent depuis longtemps.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "reperes",
      title: "Les repères selon ton objectif",
      content: (
        <>
          <p>Ces durées sont des points de départ, à ajuster selon ce que tu ressens :</p>
          <div className="guide-table">
            <table>
              <caption>Temps de repos entre deux séries</caption>
              <thead>
                <tr>
                  <th scope="col">Objectif ou exercice</th>
                  <th scope="col">Répétitions par série</th>
                  <th scope="col">Repos</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Force, séries très lourdes</th>
                  <td>1 à 5</td>
                  <td>3 à 5 min</td>
                </tr>
                <tr>
                  <th scope="row">Muscle, gros exercices (squat, développé, rowing)</th>
                  <td>6 à 12</td>
                  <td>2 à 3 min</td>
                </tr>
                <tr>
                  <th scope="row">Muscle, petits exercices (curl, élévations, mollets)</th>
                  <td>8 à 15</td>
                  <td>1 à 2 min</td>
                </tr>
                <tr>
                  <th scope="row">Endurance musculaire, circuits</th>
                  <td>15 et plus</td>
                  <td>30 s à 1 min</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Les séries d&apos;échauffement, plus légères, demandent moins : une minute suffit en général. Et le nombre de
            séries compte autant que le repos (voir{" "}
            <Link href="/guides/series-par-muscle-par-semaine">combien de séries par muscle et par semaine</Link>).
          </p>
        </>
      ),
    },
    {
      id: "ajuster",
      title: "Savoir quand repartir",
      content: (
        <>
          <p>Plutôt que de suivre le chrono à la seconde, pose-toi trois questions avant de reprendre :</p>
          <ul>
            <li>
              <strong>ton souffle est-il revenu ?</strong> Si tu es encore essoufflé, ta série sera plus courte ;
            </li>
            <li>
              <strong>peux-tu refaire presque autant de répétitions ?</strong> Perdre une ou deux répétitions d&apos;une série
              à l&apos;autre est normal, en perdre quatre veut dire que le repos était trop court ;
            </li>
            <li>
              <strong>la série était-elle près de l&apos;échec ?</strong> Plus tu t&apos;es approché de ta limite, plus il te
              faut de repos.
            </li>
          </ul>
          <p>
            Garde le même repos d&apos;une séance à l&apos;autre sur un exercice donné. Sinon, tu ne sais plus si tu as
            progressé ou si tu t&apos;es juste reposé plus longtemps. C&apos;est ce qui rend la{" "}
            <Link href="/guides/surcharge-progressive">surcharge progressive</Link> lisible.
          </p>
        </>
      ),
    },
    {
      id: "gagner-du-temps",
      title: "Gagner du temps sans perdre de travail",
      content: (
        <>
          <p>
            Trois minutes entre chaque série, ça rallonge vite une séance. Pour garder des repos assez longs sans y passer
            la soirée :
          </p>
          <ul>
            <li>
              <strong>les super sets</strong> : enchaîne deux exercices qui ne travaillent pas les mêmes muscles (un tirage
              et un développé, par exemple), puis repose-toi. Chaque muscle a son repos pendant que l&apos;autre travaille ;
            </li>
            <li>
              <strong>des repos courts sur les petits exercices</strong> : garde les longues pauses pour les gros exercices,
              où elles comptent le plus ;
            </li>
            <li>
              <strong>pas de téléphone entre les séries</strong> : c&apos;est souvent là que 2 minutes deviennent 6.
            </li>
          </ul>
          <p>
            Si tu as besoin de repos toujours plus longs pour finir tes séries, le problème n&apos;est peut-être pas le
            chrono mais ta fatigue des derniers jours. Dans ce cas, regarde plutôt du côté des{" "}
            <Link href="/guides/jours-de-repos-musculation">jours de repos entre tes séances</Link>.
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : un chrono de repos par exercice",
    text: "Dans la séance live, valider une série lance le chrono de repos de l'exercice (60 s après une série d'échauffement). Chaque exercice a son propre repos, que tu changes dans ta routine. Pendant le repos, tu ajoutes ou retires 30 secondes, ou tu le passes ; une notification et la Live Activity t'annoncent la fin et la série suivante. Ta récupération du matin compte aussi : repos rallongés de 15 s en forme normale, de 45 s en fatigue modérée.",
  },
  faq: [
    {
      question: "Une minute de repos suffit-elle pour prendre du muscle ?",
      answer:
        "Sur les petits exercices, souvent oui. Sur les gros exercices comme le squat ou le développé couché, une minute est en général trop court pour refaire autant de répétitions : vise plutôt 2 à 3 minutes.",
    },
    {
      question: "Faut-il se reposer plus longtemps quand on est fatigué ?",
      answer:
        "Oui, c'est une façon simple d'alléger une séance sans changer le programme. Si la fatigue dure plusieurs jours, allonger les repos ne suffit plus : prends un jour de repos ou allège ta semaine.",
    },
    {
      question: "Peut-on se reposer trop longtemps entre deux séries ?",
      answer:
        "Pas pour le muscle, mais pour ton emploi du temps. Au-delà de 4 ou 5 minutes, la série suivante n'est guère meilleure et la séance s'étire. Si tu as besoin d'autant de temps sur un petit exercice, la charge est peut-être trop lourde ce jour-là.",
    },
  ],
  sources: [
    study(
      "Schoenfeld et al., Journal of Strength and Conditioning Research, 2016.",
      "Longer Interset Rest Periods Enhance Muscle Strength and Hypertrophy in Resistance-Trained Men",
    ),
    study(
      "Grgic et al., European Journal of Sport Science, 2017.",
      "The effects of short versus long inter-set rest intervals in resistance training on measures of muscle hypertrophy: A systematic review",
    ),
    study(
      "Grgic et al., Sports Medicine, 2018.",
      "Effects of Rest Interval Duration in Resistance Training on Measures of Muscular Strength: A Systematic Review",
    ),
  ],
  related: ["progressiveOverload", "setsPerMuscle", "restDays"],
};
