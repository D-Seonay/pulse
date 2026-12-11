import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const sommeil: Guide = {
  slug: "sommeil-et-musculation",
  title: "Sommeil et musculation : combien d'heures dormir pour progresser ?",
  metaTitle: "Sommeil et musculation : combien d'heures ?",
  description:
    "Au moins 7 heures par nuit, plutôt 8 quand tu t'entraînes dur. Ce que le manque de sommeil coûte à tes muscles, et comment mieux dormir quand tu fais du sport.",
  answer:
    "Vise au moins 7 heures de sommeil par nuit, et plutôt 8 si tu t'entraînes dur. Une nuit courte ne ruine pas tes progrès, mais le manque de sommeil qui se répète baisse ta force, ta motivation et la construction musculaire.",
  ogTitle: ["Ta nuit décide", "de ta séance."],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 7,
  sections: [
    {
      id: "combien",
      title: "Combien d'heures dormir",
      content: (
        <>
          <p>
            Les sociétés savantes américaines du sommeil recommandent aux adultes <strong>au moins 7 heures par nuit</strong>
            , de façon régulière. Les sportifs ont souvent besoin de plus : dans une étude de l&apos;université Stanford, des
            basketteurs qui ont allongé leurs nuits pendant plusieurs semaines ont couru plus vite et mieux tiré.
          </p>
          <p>
            Le bon chiffre pour toi est celui qui te laisse réveillé sans réveil le week-end, sans coup de barre en début
            d&apos;après-midi. Si tu dors 6 heures en semaine et 9 le samedi, tu manques de sommeil.
          </p>
        </>
      ),
    },
    {
      id: "cout",
      title: "Ce que le manque de sommeil coûte à tes muscles",
      content: (
        <>
          <ul>
            <li>
              <strong>Moins de construction musculaire</strong> : dans une étude de 2021, une seule nuit blanche a réduit de
              18 % la synthèse des protéines musculaires, avec plus de cortisol et moins de testostérone le lendemain.
            </li>
            <li>
              <strong>Moins de force sur la durée de la séance</strong> : après des nuits courtes, ce sont surtout les séries
              répétées qui souffrent, plus que l&apos;effort maximal unique.
            </li>
            <li>
              <strong>Un effort qui paraît plus dur</strong> : la même charge te semble plus lourde, et tu t&apos;arrêtes plus
              tôt.
            </li>
            <li>
              <strong>Plus de blessures</strong> : chez de jeunes sportifs, dormir moins de 8 heures était associé à plus de
              blessures.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "phases",
      title: "Le sommeil profond, et ce que mesure ta montre",
      content: (
        <>
          <p>
            Une nuit enchaîne des cycles d&apos;environ 90 minutes : sommeil léger, sommeil profond, sommeil paradoxal. Le
            sommeil profond se concentre en début de nuit, et c&apos;est là qu&apos;est sécrétée la plus grande part de
            l&apos;hormone de croissance. Se coucher tard grignote donc d&apos;abord la partie la plus réparatrice.
          </p>
          <p>
            Les montres estiment ces phases à partir du mouvement et du cœur. L&apos;estimation est utile pour suivre une
            tendance, moins pour juger une nuit à la minute près.
          </p>
        </>
      ),
    },
    {
      id: "mieux-dormir",
      title: "Mieux dormir quand on s'entraîne",
      content: (
        <ul>
          <li>
            <strong>Des horaires réguliers</strong>, week-end compris : c&apos;est le levier le plus simple.
          </li>
          <li>
            <strong>La caféine avant midi ou en début d&apos;après-midi</strong> : prise six heures avant le coucher, une
            forte dose raccourcit déjà la nuit. Pense au café, mais aussi au pré-workout et aux boissons énergisantes.
          </li>
          <li>
            <strong>Peu ou pas d&apos;alcool</strong> : il aide à s&apos;endormir mais hache la seconde moitié de la nuit et
            fait monter la <Link href="/guides/frequence-cardiaque-au-repos">fréquence cardiaque au repos</Link>.
          </li>
          <li>
            <strong>Le sport le soir, oui, mais pas juste avant de dormir</strong> : une séance le soir ne gêne pas le sommeil
            de la plupart des gens, sauf un effort très intense qui finit moins d&apos;une heure avant le coucher.
          </li>
          <li>
            <strong>Une chambre fraîche, sombre et calme</strong>, et les écrans posés un peu avant.
          </li>
        </ul>
      ),
    },
    {
      id: "apres-mauvaise-nuit",
      title: "Après une mauvaise nuit : s'entraîner ou pas ?",
      content: (
        <>
          <p>
            Après une seule mauvaise nuit, tu peux t&apos;entraîner. Garde la séance prévue, mais sans chercher de record :
            moins de séries, un peu plus de repos entre elles. Une sieste de 20 à 30 minutes en début d&apos;après-midi aide.
          </p>
          <p>
            Après plusieurs nuits courtes, surtout si ta{" "}
            <Link href="/guides/vfc-variabilite-cardiaque">VFC</Link> baisse en même temps, allège vraiment ta semaine. Ajouter
            des séries ne compensera pas un sommeil qui manque (voir{" "}
            <Link href="/guides/series-par-muscle-par-semaine">combien de séries par muscle</Link>).
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : ta nuit décide de ta séance",
    text: "Le sommeil compte pour 25 % du score de récupération : la durée de ta nuit et, quand ta montre l'écrit dans Apple Santé, la part de sommeil profond. L'écran Nuit montre tes phases de sommeil. Fixe un objectif de sommeil : Pulse en déduit ton heure de coucher et peut te la rappeler chaque soir. Le journal du soir (alcool, caféine tardive, écrans, repas tardif…) te montre ensuite ce qui pèse sur tes nuits.",
  },
  faq: [
    {
      question: "6 heures de sommeil suffisent-elles pour prendre du muscle ?",
      answer:
        "On peut progresser avec 6 heures, mais moins bien : le manque de sommeil répété réduit la construction musculaire et la force. Si tu ne peux pas dormir plus la nuit, une sieste de 20 à 30 minutes aide.",
    },
    {
      question: "Faut-il éviter le sport le soir ?",
      answer:
        "Pas en général. Une séance le soir ne gêne pas le sommeil de la plupart des gens, sauf un effort très intense qui se termine moins d'une heure avant le coucher.",
    },
    {
      question: "Le pré-workout du soir gêne-t-il le sommeil ?",
      answer:
        "Souvent, oui. La caféine reste active plusieurs heures : une forte dose prise six heures avant le coucher peut déjà raccourcir la nuit. Si tu t'entraînes le soir, choisis une version sans caféine.",
    },
  ],
  sources: [
    study(
      "Watson et al., Sleep, 2015 (recommandation de l'American Academy of Sleep Medicine et de la Sleep Research Society).",
      "Recommended Amount of Sleep for a Healthy Adult: A Joint Consensus Statement of the American Academy of Sleep Medicine and Sleep Research Society",
    ),
    study(
      "Mah et al., Sleep, 2011.",
      "The effects of sleep extension on the athletic performance of collegiate basketball players",
    ),
    study(
      "Lamon et al., Physiological Reports, 2021.",
      "The effect of acute sleep deprivation on skeletal muscle protein synthesis and the hormonal environment",
    ),
    study(
      "Drake et al., Journal of Clinical Sleep Medicine, 2013.",
      "Caffeine effects on sleep taken 0, 3, or 6 hours before going to bed",
    ),
    study(
      "Stutz, Eiholzer et Spengler, Sports Medicine, 2019.",
      "Effects of Evening Exercise on Sleep in Healthy Participants: A Systematic Review and Meta-Analysis",
    ),
    study(
      "Milewski et al., Journal of Pediatric Orthopaedics, 2014.",
      "Chronic lack of sleep is associated with increased sports injuries in adolescent athletes",
    ),
  ],
  related: ["vfc-variabilite-cardiaque", "frequence-cardiaque-au-repos", "jours-de-repos-musculation"],
};
