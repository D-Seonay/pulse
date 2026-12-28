import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const scoreRecuperation: Guide = {
  key: "recoveryScore",
  locale: "fr",
  slug: "score-de-recuperation",
  title: "Score de récupération : comment il se calcule, et comment l'avoir sur Apple Watch sans abonnement",
  metaTitle: "Score de récupération Apple Watch sans abonnement",
  description:
    "Un score de récupération réunit ta nuit, ta VFC et ta fréquence au repos, comparées à ta normale. Comment il se calcule, se lit, et s'obtient sans abonnement.",
  answer:
    "Un score de récupération résume chaque matin ta nuit, ta variabilité cardiaque (VFC) et ta fréquence cardiaque au repos, comparées à ta propre normale. Il sert à choisir l'intensité de ta séance, pas à poser un diagnostic. Si ta montre écrit ces mesures dans Apple Santé, une app peut le calculer sans bracelet de plus ni abonnement.",
  ogTitle: ["Ton score du matin,", "sans abonnement."],
  published: "2026-12-12",
  updated: "2026-12-28",
  minutes: 6,
  sections: [
    {
      id: "definition",
      title: "Ce qu'est un score de récupération",
      content: (
        <>
          <p>
            C&apos;est un chiffre que tu lis le matin, souvent sur 100, qui dit à quel point ton corps s&apos;est remis des
            jours précédents. Il ne mesure pas tes muscles directement : il lit des signaux pris pendant la nuit, qui
            reflètent ta fatigue générale.
          </p>
          <p>
            Son intérêt est pratique : décider si tu fais la séance prévue, si tu l&apos;allèges ou si tu prends un jour de
            repos. Sans score, tu te fies à ton ressenti, qui est utile mais facile à tromper (un café, une bonne humeur, et
            la fatigue passe inaperçue).
          </p>
        </>
      ),
    },
    {
      id: "calcul",
      title: "Comment ces scores sont construits",
      content: (
        <>
          <p>La plupart des scores de récupération reposent sur les trois mêmes signaux :</p>
          <ul>
            <li>
              <strong>Le sommeil</strong> : sa durée, parfois la part de sommeil profond, parfois le manque accumulé sur
              plusieurs nuits (voir <Link href="/guides/sommeil-et-musculation">sommeil et musculation</Link>).
            </li>
            <li>
              <strong>La VFC</strong> : elle monte quand le corps récupère et baisse sous la fatigue, le stress ou
              l&apos;alcool (voir <Link href="/guides/vfc-variabilite-cardiaque">lire sa VFC sur Apple Watch</Link>).
            </li>
            <li>
              <strong>La fréquence cardiaque au repos</strong> : quelques battements de plus que d&apos;habitude signalent
              souvent une fatigue ou une maladie qui commence (voir{" "}
              <Link href="/guides/frequence-cardiaque-au-repos">fréquence cardiaque au repos</Link>).
            </li>
          </ul>
          <p>
            Le point clé, c&apos;est la <strong>ligne de base</strong> : chaque mesure est comparée à ta propre normale des
            une ou deux semaines d&apos;avant, pas à une moyenne de la population. Chaque signal devient une note, puis les
            notes sont pondérées et additionnées. Certains produits ajoutent d&apos;autres mesures (fréquence respiratoire,
            température de la peau, effort de la veille).
          </p>
          <p>
            Comme les signaux, les méthodes et les poids changent d&apos;un produit à l&apos;autre, un 70 chez l&apos;un ne
            vaut pas un 70 chez l&apos;autre. Compare ton score à lui-même, jour après jour.
          </p>
        </>
      ),
    },
    {
      id: "lire",
      title: "Comment le lire",
      content: (
        <>
          <ul>
            <li>
              <strong>Regarde la tendance, pas un seul matin</strong> : les études sur les athlètes conseillent de suivre la
              VFC sur plusieurs jours (une moyenne sur 7 jours) plutôt qu&apos;une valeur isolée.
            </li>
            <li>
              <strong>Regarde ce qui l&apos;a fait baisser</strong> : une nuit courte après une soirée tardive ne dit pas la
              même chose qu&apos;une VFC basse avec une fréquence au repos qui monte depuis trois jours.
            </li>
            <li>
              <strong>Laisse-lui le temps d&apos;apprendre</strong> : les deux premières semaines, ta ligne de base se
              construit et le score est moins sûr.
            </li>
            <li>
              <strong>Garde ton ressenti</strong> : un score haut n&apos;oblige pas à forcer si tu te sens mal, et un score
              bas un seul matin n&apos;est pas une raison d&apos;annuler.
            </li>
          </ul>
          <p>
            Des études ont comparé un plan fixe à un entraînement guidé chaque matin par la VFC : séance dure quand elle est
            dans la normale, séance facile quand elle baisse. Les groupes guidés progressaient autant ou mieux, avec moins de
            séances dures. Un score de récupération reste un repère d&apos;entraînement : des symptômes qui durent, une
            fréquence au repos anormalement haute ou des malaises demandent un avis médical.
          </p>
        </>
      ),
    },
    {
      id: "produits",
      title: "Whoop, Oura, Garmin, Apple Watch : qui donne quoi",
      content: (
        <>
          <ul>
            <li>
              <strong>Whoop</strong> fonctionne avec son propre bracelet, sans écran, et un abonnement payant. Son score de
              récupération s&apos;appuie notamment sur la VFC, la fréquence au repos et le sommeil.
            </li>
            <li>
              <strong>Oura</strong> est une bague, avec un score du matin (Readiness) ; l&apos;ensemble de ses fonctions
              demande un abonnement.
            </li>
            <li>
              <strong>Garmin</strong> propose sur certaines de ses montres des repères comme Body Battery et Training
              Readiness.
            </li>
            <li>
              <strong>L&apos;Apple Watch</strong> enregistre la VFC, la fréquence au repos et le sommeil dans l&apos;app
              Santé de l&apos;iPhone. Depuis watchOS 27, l&apos;Apple Watch Series 12 et l&apos;Apple Watch Ultra 4 ont un
              score du jour, Préparation, sur 10, qui s&apos;appuie sur l&apos;activité récente, les signes vitaux et le
              score de sommeil ; Apple ne publie pas son calcul. Sur les autres modèles, l&apos;app Santé montre ces mesures
              une par une : pour les réunir en un score du matin comparé à ta normale, il faut une app qui les lit.
            </li>
          </ul>
          <p>
            Pour le sommeil, les études de validation comparent montres, bagues et bracelets aux mesures d&apos;un
            laboratoire du sommeil : ces appareils estiment bien le temps de sommeil, moins bien la répartition en phases.
            Un score qui s&apos;appuie surtout sur la durée et sur ta propre normale tolère mieux ces écarts.
          </p>
        </>
      ),
    },
    {
      id: "apple-watch",
      title: "Avoir un score avec une Apple Watch, sans abonnement",
      content: (
        <>
          <p>
            Si tu as déjà une Apple Watch, ou une autre montre qui écrit le sommeil, la VFC et la fréquence au repos dans
            Apple Santé, tu as les mesures. Il reste trois choses :
          </p>
          <ul>
            <li>
              <strong>Porter la montre la nuit</strong>, avec le suivi du sommeil activé, pour que la VFC et le sommeil
              soient enregistrés.
            </li>
            <li>
              <strong>Une app qui lit Apple Santé</strong> avec ton accord, construit ta ligne de base et calcule le score
              chaque matin.
            </li>
            <li>
              <strong>Deux semaines de patience</strong>, le temps que ta normale se mette en place.
            </li>
          </ul>
          <p>
            Dans Pulse, le score range ta journée dans l&apos;un de quatre états, et chaque état change la séance prévue :
          </p>
          <ul>
            <li>
              <strong>Forme optimale (90 et plus)</strong> : la séance prévue, telle quelle.
            </li>
            <li>
              <strong>Forme normale (65 à 89)</strong> : la séance prévue, avec 15 secondes de repos en plus entre les
              séries.
            </li>
            <li>
              <strong>Fatigue modérée (40 à 64)</strong> : environ 20 % de séries en moins, effort plafonné à RPE 7,5 et 45
              secondes de repos en plus. Un fractionné s&apos;allège ou devient une sortie facile, une sortie longue
              raccourcit.
            </li>
            <li>
              <strong>Surmenage (moins de 40)</strong> : 20 minutes de mobilité ou du repos, au choix ; pour la course, du
              repos conseillé.
            </li>
          </ul>
          <p>
            Les charges n&apos;augmentent que les jours en forme normale ou optimale (voir aussi{" "}
            <Link href="/guides/jours-de-repos-musculation">combien de jours de repos</Link>).
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : un score chaque matin, gratuit et sans compte",
    text: "Pulse lit dans Apple Santé la VFC (SDNN), la fréquence cardiaque au repos et le sommeil de ta montre. La VFC compte pour 50 % du score, comparée à la médiane de tes 14 jours d'avant (une nuit hors norme ne déplace pas ta normale) ; la fréquence au repos pour 25 %, comparée à ta moyenne des 7 jours d'avant ; le sommeil pour 25 %, avec ta dernière nuit face à ton objectif et le manque des 7 dernières nuits. Le facteur VFC entre dès 5 nuits, la ligne de base est complète après 14. Sans montre, un check-in de trois questions (sommeil, courbatures et douleurs, motivation) donne un score estimé. Pulse est gratuit, sans compte ni abonnement, et les valeurs lues dans Apple Santé restent sur ton iPhone (iOS 26 ou plus récent).",
  },
  faq: [
    {
      question: "Peut-on avoir un score de récupération sans abonnement ?",
      answer:
        "Oui, si ta montre écrit déjà le sommeil, la VFC et la fréquence au repos dans Apple Santé : une app peut lire ces mesures et calculer le score sur ton iPhone. Pulse le fait gratuitement, sans compte ni abonnement.",
    },
    {
      question: "L'Apple Watch donne-t-elle un score de récupération ?",
      answer:
        "Sur l'Apple Watch Series 12 et l'Apple Watch Ultra 4, oui : depuis watchOS 27, l'app Préparation donne un score du jour sur 10. Les autres modèles enregistrent la VFC, la fréquence cardiaque au repos et le sommeil dans l'app Santé, où tu les vois une par une : pour les réunir en un score du matin comparé à ta normale, il faut une app qui les lit, comme Pulse.",
    },
    {
      question: "Peut-on comparer les scores de deux appareils ?",
      answer:
        "Non. Chaque produit choisit ses signaux, sa façon de mesurer la VFC et ses poids : le même matin peut donner deux chiffres différents. Compare chaque score à lui-même, sur plusieurs jours.",
    },
    {
      question: "Mon score est bas mais je me sens bien : je m'entraîne ?",
      answer:
        "Un seul matin bas, c'est souvent passager : regarde quel signal l'a fait baisser et fais une séance un peu plus légère plutôt que de l'annuler. Si le score reste bas plusieurs jours, prends un jour de repos.",
    },
  ],
  sources: [
    study(
      "Kiviniemi et al., European Journal of Applied Physiology, 2007.",
      "Endurance training guided individually by daily heart rate variability measurements",
    ),
    study(
      "Plews et al., Sports Medicine, 2013.",
      "Training adaptation and heart rate variability in elite endurance athletes: opening the door to effective monitoring",
    ),
    study(
      "Javaloyes et al., International Journal of Sports Physiology and Performance, 2019.",
      "Training Prescription Guided by Heart-Rate Variability in Cycling",
    ),
    study(
      "Miller et al., Sensors, 2022.",
      "A Validation of Six Wearable Devices for Estimating Sleep, Heart Rate and Heart Rate Variability in Healthy Adults",
    ),
  ],
  related: ["hrv", "restingHeartRate", "sleep"],
};
