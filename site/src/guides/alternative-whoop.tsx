import Link from "next/link";
import { GuideTable } from "@/components/guides/GuideTable";
import { study } from "./sources";
import type { Guide } from "./types";

export const alternativeWhoop: Guide = {
  key: "whoopAlternative",
  locale: "fr",
  slug: "alternative-whoop",
  title: "Alternative à Whoop : un score de récupération sans abonnement, avec la montre que tu as déjà",
  metaTitle: "Alternative à Whoop sans abonnement",
  description:
    "Whoop demande un bracelet et un abonnement. Si ta montre écrit déjà sommeil, VFC et FC au repos dans Apple Santé, une app gratuite donne le même genre de score.",
  answer:
    "Le score de récupération de Whoop repose surtout sur la VFC, la fréquence cardiaque au repos et le sommeil, mesurés par son bracelet et lus avec un abonnement. Si tu portes déjà une Apple Watch la nuit, ces mesures sont dans Apple Santé : une app comme Pulse peut les comparer à ta normale et te donner un score chaque matin, gratuitement. Tu perds le bracelet porté sans interruption ; tu gardes l'essentiel du score.",
  ogTitle: ["Le score de Whoop,", "sans abonnement."],
  published: "2026-12-28",
  updated: "2026-12-28",
  minutes: 5,
  sections: [
    {
      id: "whoop",
      title: "Ce que fait Whoop",
      content: (
        <>
          <p>
            Whoop est un bracelet sans écran, porté jour et nuit, qui se recharge au poignet. Il ne se vend pas seul : le
            bracelet est fourni avec un abonnement annuel, en plusieurs formules. L&apos;app marche sur iPhone et sur
            Android, avec un compte Whoop.
          </p>
          <p>
            Chaque matin, Whoop donne un score de récupération en pourcentage. Il s&apos;appuie sur la variabilité cardiaque
            (VFC), la fréquence cardiaque au repos, la fréquence respiratoire et le sommeil, comparés à tes propres valeurs
            habituelles. Whoop y ajoute un score d&apos;effort de la journée (le Strain) et des conseils de sommeil.
          </p>
          <p>
            Son point fort, c&apos;est la mesure continue : on oublie le bracelet, il ne quitte jamais le poignet. Pour le
            sommeil, une étude l&apos;a comparé à un laboratoire du sommeil : il estime bien le temps de sommeil, moins bien
            la répartition en phases, comme les autres montres et bagues.
          </p>
        </>
      ),
    },
    {
      id: "apple-watch",
      title: "Ce que ton Apple Watch mesure déjà",
      content: (
        <>
          <p>
            Portée la nuit avec le suivi du sommeil activé, l&apos;Apple Watch écrit dans Apple Santé les trois mesures qui
            font l&apos;essentiel d&apos;un score de récupération :
          </p>
          <ul>
            <li>
              <strong>le sommeil</strong>, avec ses phases (voir{" "}
              <Link href="/guides/sommeil-et-musculation">sommeil et musculation</Link>) ;
            </li>
            <li>
              <strong>la VFC</strong>, en SDNN, là où Whoop donne la RMSSD : les deux suivent la même tendance, mais leurs
              chiffres ne se comparent pas (voir <Link href="/guides/vfc-variabilite-cardiaque">lire sa VFC</Link>) ;
            </li>
            <li>
              <strong>la fréquence cardiaque au repos</strong> (voir{" "}
              <Link href="/guides/frequence-cardiaque-au-repos">fréquence cardiaque au repos</Link>).
            </li>
          </ul>
          <p>
            Depuis watchOS 27, Apple a son propre score du jour, Préparation, sur 10, mais seulement sur l&apos;Apple Watch
            Series 12 et l&apos;Apple Watch Ultra 4. Sur les autres modèles, les mesures sont là, une par une, dans
            l&apos;app Santé : il manque une app qui les réunit en un score comparé à ta normale (voir{" "}
            <Link href="/guides/score-de-recuperation">comment se calcule un score de récupération</Link>).
          </p>
        </>
      ),
    },
    {
      id: "comparatif",
      title: "Whoop ou Apple Watch avec Pulse : le comparatif",
      content: (
        <>
          <GuideTable caption="Whoop ou Apple Watch avec Pulse">
            <thead>
              <tr>
                <th scope="col">Critère</th>
                <th scope="col">Whoop</th>
                <th scope="col">Apple Watch avec Pulse</th>
              </tr>
            </thead>
            <tbody>
              <tr>
                <th scope="row">Matériel</th>
                <td>Bracelet sans écran, fourni avec l&apos;abonnement</td>
                <td>La montre que tu as déjà (ou une autre qui écrit dans Apple Santé)</td>
              </tr>
              <tr>
                <th scope="row">Prix</th>
                <td>Abonnement annuel</td>
                <td>Gratuit, sans achat intégré</td>
              </tr>
              <tr>
                <th scope="row">Mesures du score</th>
                <td>VFC (RMSSD), FC au repos, fréquence respiratoire, sommeil</td>
                <td>VFC (SDNN), FC au repos, sommeil</td>
              </tr>
              <tr>
                <th scope="row">Ce que change le score</th>
                <td>Un repère d&apos;effort pour la journée</td>
                <td>La séance de musculation ou de course du jour, ajustée automatiquement</td>
              </tr>
              <tr>
                <th scope="row">Téléphone</th>
                <td>iPhone et Android</td>
                <td>iPhone seulement (iOS 26 ou plus récent)</td>
              </tr>
              <tr>
                <th scope="row">Compte et données</th>
                <td>Compte Whoop, données synchronisées par Whoop</td>
                <td>Sans compte ; les valeurs lues dans Apple Santé restent sur l&apos;iPhone</td>
              </tr>
            </tbody>
          </GuideTable>
          <p>
            Les deux scores ne se comparent pas chiffre à chiffre : chaque produit choisit ses mesures et ses poids. Ce qui
            compte, c&apos;est de suivre un même score sur plusieurs jours, et de t&apos;en servir : des études ont comparé
            un plan fixe à un entraînement réglé chaque matin sur la VFC, et les groupes guidés progressaient autant ou mieux,
            avec moins de séances dures.
          </p>
        </>
      ),
    },
    {
      id: "limites",
      title: "Ce que tu perds sans Whoop",
      content: (
        <>
          <ul>
            <li>
              <strong>La recharge</strong> : l&apos;Apple Watch doit être rechargée souvent, à un moment où tu ne dors pas.
              Une nuit sans montre, c&apos;est une nuit sans mesure.
            </li>
            <li>
              <strong>La fréquence respiratoire</strong> n&apos;entre pas dans le score de Pulse : il s&apos;en tient à la
              VFC, à la fréquence au repos et au sommeil.
            </li>
            <li>
              <strong>Android</strong> : Pulse n&apos;existe que sur iPhone.
            </li>
            <li>
              <strong>Le confort de nuit</strong> : certains dorment mieux avec un bracelet fin qu&apos;avec une montre.
            </li>
          </ul>
          <p>
            Si tu n&apos;as pas encore de montre et que tu veux surtout un score porté sans y penser, Whoop reste un choix
            cohérent. Si tu portes déjà une Apple Watch, un abonnement de plus n&apos;ajoute pas grand-chose au score
            lui-même. Whoop est une marque de WHOOP, Inc. ; Pulse n&apos;y est pas lié.
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : le score du matin, sans bracelet de plus",
    text: "Pulse lit dans Apple Santé la VFC (SDNN), la fréquence cardiaque au repos et le sommeil de ta montre. La VFC compte pour 50 % du score, comparée à la médiane de tes 14 jours d'avant ; la fréquence au repos pour 25 %, comparée à ta moyenne des 7 jours d'avant ; le sommeil pour 25 %. Le score range ta journée dans l'un de quatre états, et la séance de musculation ou de course du jour s'ajuste : charges qui n'augmentent que les jours en forme, séries en moins et repos plus long quand la fatigue monte. Sans montre, un check-in de trois questions donne un score estimé. Gratuit, sans compte ni abonnement, sur iPhone (iOS 26 ou plus récent).",
  },
  faq: [
    {
      question: "Existe-t-il une alternative gratuite à Whoop ?",
      answer:
        "Si tu as déjà une Apple Watch, oui : elle mesure le sommeil, la VFC et la fréquence cardiaque au repos, et une app comme Pulse en tire un score de récupération chaque matin, gratuitement, sans compte ni abonnement.",
    },
    {
      question: "Peut-on avoir le score de récupération de Whoop sur Apple Watch ?",
      answer:
        "Pas le score de Whoop lui-même, qui reste propre à son bracelet. Mais l'Apple Watch mesure les mêmes signaux principaux, et une app peut en tirer un score du même genre, comparé à ta propre normale.",
    },
    {
      question: "Le score de Pulse vaut-il celui de Whoop ?",
      answer:
        "Ils ne se comparent pas chiffre à chiffre : Whoop ajoute la fréquence respiratoire et mesure la VFC autrement (RMSSD contre SDNN sur l'Apple Watch). Les deux visent la même chose, repérer ta fatigue : compare chaque score à lui-même, sur plusieurs jours.",
    },
    {
      question: "Faut-il porter l'Apple Watch la nuit ?",
      answer:
        "Oui : la VFC et le sommeil sont mesurés pendant la nuit. Recharge la montre à un autre moment de la journée, par exemple le matin ou pendant la douche.",
    },
  ],
  sources: [
    study(
      "Miller et al., Journal of Sports Sciences, 2020.",
      "A validation study of the WHOOP strap against polysomnography to assess sleep",
    ),
    study(
      "Miller et al., Sensors, 2022.",
      "A Validation of Six Wearable Devices for Estimating Sleep, Heart Rate and Heart Rate Variability in Healthy Adults",
    ),
    study(
      "Kiviniemi et al., European Journal of Applied Physiology, 2007.",
      "Endurance training guided individually by daily heart rate variability measurements",
    ),
  ],
  related: ["recoveryScore", "hrv", "sleep"],
};
