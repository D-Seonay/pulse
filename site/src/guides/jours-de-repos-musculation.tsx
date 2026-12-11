import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const joursDeRepos: Guide = {
  key: "restDays",
  locale: "fr",
  slug: "jours-de-repos-musculation",
  title: "Combien de jours de repos entre deux séances de musculation ?",
  metaTitle: "Jours de repos en musculation : combien ?",
  description:
    "Environ 48 heures entre deux séances dures d'un même muscle, et au moins un jour sans séance par semaine. Les repères, et les signes qu'il faut plus de repos.",
  answer:
    "Laisse environ 48 heures entre deux séances difficiles qui sollicitent les mêmes muscles, et garde au moins un jour sans musculation par semaine. Tu peux t'entraîner plusieurs jours de suite si tu alternes les groupes musculaires.",
  ogTitle: ["Combien de jours", "de repos ?"],
  published: "2026-12-11",
  updated: "2026-12-12",
  minutes: 6,
  sections: [
    {
      id: "entre-les-seances",
      title: "Le muscle se construit entre les séances",
      content: (
        <>
          <p>
            Une séance de musculation ne fait pas grossir le muscle sur le moment : elle le fatigue et lui envoie un signal.
            La construction vient après. Chez l&apos;humain, la synthèse des protéines musculaires reste élevée pendant un à
            deux jours après une séance lourde. C&apos;est pendant ce temps, et surtout pendant le sommeil, que le muscle se
            répare et se renforce.
          </p>
          <p>
            Revenir trop tôt sur un muscle encore fatigué, c&apos;est s&apos;entraîner moins lourd, avec une technique moins
            propre, sans gagner plus. À l&apos;inverse, attendre une semaine entre deux séances d&apos;un même muscle laisse
            passer des occasions de progresser.
          </p>
        </>
      ),
    },
    {
      id: "48-heures",
      title: "Le repère des 48 heures",
      content: (
        <>
          <p>
            Les recommandations de l&apos;American College of Sports Medicine conseillent d&apos;espacer d&apos;au moins
            48 heures deux séances qui travaillent le même groupe musculaire. C&apos;est un point de départ, qui bouge selon :
          </p>
          <ul>
            <li>
              <strong>le volume</strong> : 12 séries de jambes demandent plus de repos que 4 séries de mollets ;
            </li>
            <li>
              <strong>le type d&apos;effort</strong> : les descentes lentes et les exercices nouveaux donnent plus de{" "}
              <Link href="/guides/courbatures-entrainement">courbatures</Link> ;
            </li>
            <li>
              <strong>ton sommeil, ton stress et ton âge</strong> : ils changent la vitesse de récupération d&apos;une semaine
              à l&apos;autre.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "exemples",
      title: "Trois semaines types",
      content: (
        <>
          <p>Ces trois organisations respectent les 48 heures pour chaque muscle :</p>
          <div className="guide-table">
            <table>
              <caption>Exemples de semaines d&apos;entraînement</caption>
              <thead>
                <tr>
                  <th scope="col">Programme</th>
                  <th scope="col">Jours de séance</th>
                  <th scope="col">Jours sans musculation</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Corps entier, 3 jours</th>
                  <td>Lundi, mercredi, vendredi</td>
                  <td>4</td>
                </tr>
                <tr>
                  <th scope="row">Haut / bas, 4 jours</th>
                  <td>Lundi haut, mardi bas, jeudi haut, vendredi bas</td>
                  <td>3</td>
                </tr>
                <tr>
                  <th scope="row">Push / pull / jambes, 6 jours</th>
                  <td>Push, pull, jambes, push, pull, jambes</td>
                  <td>1</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Plus tu as de jours de séance, plus chacune doit rester raisonnable. Six séances par semaine ne marchent que si le
            volume de chaque muscle reste dans le repère de{" "}
            <Link href="/guides/series-par-muscle-par-semaine">10 à 20 séries par semaine</Link>.
          </p>
        </>
      ),
    },
    {
      id: "signes",
      title: "Les signes qu'il te faut plus de repos",
      content: (
        <>
          <p>Un seul de ces signes ne veut pas dire grand-chose. Plusieurs en même temps, quelques jours de suite, oui :</p>
          <ul>
            <li>tes charges ou tes répétitions baissent sur plusieurs séances ;</li>
            <li>tes courbatures durent plus de trois ou quatre jours ;</li>
            <li>
              ta <Link href="/guides/frequence-cardiaque-au-repos">fréquence cardiaque au repos</Link> est plus haute que
              d&apos;habitude plusieurs matins de suite ;
            </li>
            <li>
              ta <Link href="/guides/vfc-variabilite-cardiaque">variabilité cardiaque (VFC)</Link> reste sous ta normale ;
            </li>
            <li>tu dors mal, tu n&apos;as plus envie d&apos;aller t&apos;entraîner, tes articulations tirent.</li>
          </ul>
          <p>
            Dans ce cas, allège pendant quelques jours : moins de séries, des charges un peu plus basses, ou un jour de repos
            de plus. Une semaine plus légère ne fait rien perdre.
          </p>
        </>
      ),
    },
    {
      id: "repos-actif",
      title: "Se reposer ne veut pas dire ne rien faire",
      content: (
        <>
          <p>
            Un jour sans musculation peut être un jour de marche, de vélo tranquille ou de mobilité. Le mouvement léger ne
            gêne pas la récupération, et beaucoup de gens se sentent moins raides le lendemain.
          </p>
          <p>
            Le reste de la récupération se joue hors de la salle : dormir assez (voir{" "}
            <Link href="/guides/sommeil-et-musculation">sommeil et musculation</Link>) et manger assez de protéines. Pour
            prendre du muscle, les études situent le plafond utile autour de 1,6 g de protéines par kilo de poids de corps et
            par jour.
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : ta nuit décide du repos",
    text: "Chaque matin, Pulse compare ton sommeil, ta VFC et ta fréquence cardiaque au repos à ta normale. En forme optimale, la séance prévue reste telle quelle ; en forme normale, seuls les repos s'allongent de 15 secondes. En fatigue modérée, elle s'allège : environ 20 % de séries en moins, effort plafonné à RPE 7,5 et repos rallongés. En surmenage, Pulse te propose 20 minutes de mobilité ou du repos, au choix.",
  },
  faq: [
    {
      question: "Peut-on faire de la musculation tous les jours ?",
      answer:
        "Oui, si tu changes de muscles d'un jour à l'autre et que le volume de chaque muscle reste raisonnable. Garde quand même au moins un jour sans séance par semaine, et lève le pied si tes charges baissent.",
    },
    {
      question: "Faut-il attendre que les courbatures disparaissent ?",
      answer:
        "Pas forcément. Des courbatures légères n'empêchent pas une séance, surtout sur d'autres muscles. Si elles sont fortes sur le muscle à travailler, décale la séance ou allège-la.",
    },
    {
      question: "Prendre une semaine de repos fait-il perdre du muscle ?",
      answer:
        "Non. Une à deux semaines d'arrêt ne font pas perdre de muscle de façon notable, et la force revient vite à la reprise. Reprends simplement un peu plus léger la première séance.",
    },
  ],
  sources: [
    study(
      "Garber et al., Medicine & Science in Sports & Exercise, 2011 (position de l'American College of Sports Medicine).",
      "Quantity and quality of exercise for developing and maintaining cardiorespiratory, musculoskeletal, and neuromotor fitness in apparently healthy adults: guidance for prescribing exercise",
    ),
    study(
      "Phillips et al., American Journal of Physiology, 1997.",
      "Mixed muscle protein synthesis and breakdown after resistance exercise in humans",
    ),
    study(
      "Morton et al., British Journal of Sports Medicine, 2018.",
      "A systematic review, meta-analysis and meta-regression of the effect of protein supplementation on resistance training-induced gains in muscle mass and strength in healthy adults",
    ),
  ],
  related: ["setsPerMuscle", "soreness", "sleep"],
};
