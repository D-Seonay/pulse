import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const tempsRecuperation: Guide = {
  key: "recoveryTime",
  locale: "fr",
  slug: "temps-de-recuperation-musculaire",
  title: "Temps de récupération musculaire : combien de temps après la musculation ?",
  metaTitle: "Temps de récupération musculaire : combien ?",
  description:
    "48 à 72 heures en général pour qu'un muscle récupère d'une séance dure. Ce qui fait varier ce temps, et comment savoir si ton muscle est prêt à repartir.",
  answer:
    "Compte en général 48 à 72 heures pour qu'un muscle récupère d'une séance dure. Une séance légère se récupère en un jour environ, une grosse séance ou un exercice nouveau peut demander 4 à 5 jours. Pendant ce temps, tu peux entraîner d'autres muscles.",
  ogTitle: ["Combien de temps", "pour récupérer ?"],
  published: "2026-12-12",
  updated: "2026-12-12",
  minutes: 6,
  sections: [
    {
      id: "ce-qui-recupere",
      title: "Ce qui récupère après une séance",
      content: (
        <>
          <p>Après une séance de musculation, trois choses récupèrent, chacune à son rythme :</p>
          <ul>
            <li>
              <strong>les réserves d&apos;énergie</strong> du muscle : elles se refont en quelques heures à un jour, si tu
              manges assez ;
            </li>
            <li>
              <strong>la construction</strong> : la synthèse des protéines musculaires fait plus que doubler 24 heures après
              une séance lourde, puis revient presque à la normale vers 36 heures ;
            </li>
            <li>
              <strong>la force et les petites lésions des fibres</strong> : c&apos;est le plus lent, souvent 2 à 3 jours,
              parfois plus après une séance très dure.
            </li>
          </ul>
          <p>
            Un muscle n&apos;a donc pas un seul temps de récupération. Pour savoir quand le retravailler, c&apos;est surtout
            la force qui compte : tant qu&apos;elle n&apos;est pas revenue, une nouvelle séance dure rapporte moins et se fait
            avec une technique moins propre.
          </p>
        </>
      ),
    },
    {
      id: "combien-de-temps",
      title: "Combien de temps selon ta séance",
      content: (
        <>
          <p>
            Le repère courant est de 48 heures entre deux séances dures d&apos;un même muscle (voir{" "}
            <Link href="/guides/jours-de-repos-musculation">combien de jours de repos</Link>). Mais la durée change surtout
            avec le volume de la séance et la nouveauté de l&apos;effort :
          </p>
          <div className="guide-table">
            <table>
              <caption>Temps de récupération indicatif d&apos;un muscle</caption>
              <thead>
                <tr>
                  <th scope="col">Séance</th>
                  <th scope="col">Exemple</th>
                  <th scope="col">Récupération</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Légère</th>
                  <td>3 ou 4 séries, loin de l&apos;échec</td>
                  <td>Environ 24 heures</td>
                </tr>
                <tr>
                  <th scope="row">Classique</th>
                  <td>6 à 10 séries dures pour le muscle</td>
                  <td>Environ 48 heures</td>
                </tr>
                <tr>
                  <th scope="row">Gros volume</th>
                  <td>Plus de 10 séries, beaucoup jusqu&apos;à l&apos;échec</td>
                  <td>72 heures ou plus</td>
                </tr>
                <tr>
                  <th scope="row">Nouvelle</th>
                  <td>Exercice jamais fait, reprise, descentes très lentes</td>
                  <td>3 à 5 jours</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Ce sont des ordres de grandeur, pas des règles. Une étude sur des hommes entraînés le montre bien : après 8 séries
            de 10 répétitions aux jambes, leur force n&apos;était toujours pas revenue 72 heures plus tard. Après 8 séries de
            3 répétitions plus lourdes, elle était revenue. C&apos;est le volume, plus que la charge, qui allonge la
            récupération.
          </p>
        </>
      ),
    },
    {
      id: "facteurs",
      title: "Ce qui accélère ou ralentit la récupération",
      content: (
        <>
          <ul>
            <li>
              Ton niveau : un muscle habitué à un exercice récupère plus vite. Les premières semaines, et après un changement
              de programme, prévois plus de repos et attends-toi à des{" "}
              <Link href="/guides/courbatures-entrainement">courbatures</Link>.
            </li>
            <li>
              Ton sommeil : une grande part de la réparation se fait la nuit. Une semaine de nuits courtes ralentit tout (voir{" "}
              <Link href="/guides/sommeil-et-musculation">sommeil et musculation</Link>).
            </li>
            <li>
              Ce que tu manges : assez de protéines, autour de 1,6 g par kilo de poids de corps et par jour, et assez de
              calories. En régime strict, la récupération est plus lente.
            </li>
            <li>Ton âge : avec les années, il faut souvent un peu plus de temps entre deux séances dures.</li>
            <li>
              Le reste de ta vie : un travail physique, une période de stress ou une maladie récente pèsent aussi sur la
              récupération.
            </li>
          </ul>
          <p>
            Les bains froids, les massages ou les rouleaux peuvent soulager les courbatures, mais ils ne remplacent ni le
            sommeil ni l&apos;alimentation.
          </p>
        </>
      ),
    },
    {
      id: "savoir",
      title: "Comment savoir si un muscle a récupéré",
      content: (
        <>
          <p>Aucune mesure simple ne dit où en est un muscle, mais quelques repères marchent bien :</p>
          <ul>
            <li>l&apos;échauffement : si tes charges habituelles montent normalement, le muscle est prêt ;</li>
            <li>
              le mouvement : une raideur légère qui passe en quelques minutes ne gêne pas, une douleur qui limite
              l&apos;amplitude, si ;
            </li>
            <li>
              tes chiffres d&apos;une séance à l&apos;autre : si tes répétitions baissent sur le même exercice, la séance
              d&apos;avant n&apos;est pas encore digérée ;
            </li>
            <li>
              ton état le matin : une fréquence cardiaque au repos plus haute que d&apos;habitude ou une VFC sous ta normale
              signalent une fatigue générale, pas celle d&apos;un muscle précis.
            </li>
          </ul>
          <p>
            Une douleur qui ne baisse pas après une semaine n&apos;est plus une question de récupération : demande un avis
            médical. Un muscle très gonflé ou des urines foncées après une séance très dure :{" "}
            <strong>consulte un médecin rapidement</strong>.
          </p>
        </>
      ),
    },
    {
      id: "organiser",
      title: "Progresser sans attendre que tout ait récupéré",
      content: (
        <>
          <p>
            Tu n&apos;as pas besoin que tout ton corps ait récupéré pour t&apos;entraîner : pendant que tes jambes récupèrent,
            tu peux travailler le haut du corps. C&apos;est tout l&apos;intérêt des programmes haut / bas ou push / pull /
            jambes.
          </p>
          <p>
            Pour un muscle donné, une revue de 25 études montre qu&apos;à nombre de séries égal, le travailler une, deux ou
            trois fois par semaine donne une prise de muscle très proche. Répartir tes séries en deux séances a surtout un
            avantage pratique : des séances plus courtes, des séries faites avec plus de fraîcheur, et moins de fatigue à
            récupérer après chacune. Garde le total dans le repère de{" "}
            <Link href="/guides/series-par-muscle-par-semaine">10 à 20 séries par semaine</Link>.
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : ta récupération décide de la charge",
    text: "Chaque matin, Pulse compare ton sommeil, ta VFC et ta fréquence cardiaque au repos à ta normale pour calculer ton score de récupération. La charge n'augmente que les jours où ta récupération est normale ou optimale. En fatigue modérée, la séance s'allège : environ 20 % de séries en moins, effort plafonné à RPE 7,5 et repos rallongés. En surmenage, Pulse te propose 20 minutes de mobilité ou du repos, au choix.",
  },
  faq: [
    {
      question: "Combien de temps un muscle met-il à récupérer ?",
      answer:
        "En général 48 à 72 heures après une séance dure. Une séance légère se récupère en un jour environ, une grosse séance ou un exercice nouveau peut demander 4 à 5 jours.",
    },
    {
      question: "Peut-on retravailler un muscle qui n'a pas fini de récupérer ?",
      answer:
        "Oui, s'il ne reste qu'une légère fatigue ou de petites courbatures : fais une séance plus légère. Si tes charges habituelles ne passent pas à l'échauffement, attends un jour de plus.",
    },
    {
      question: "Les gros muscles récupèrent-ils plus lentement ?",
      answer:
        "Souvent, oui, surtout parce qu'on les travaille avec plus de charge et plus de séries. Après une grosse séance de jambes, compte plutôt 72 heures que 48.",
    },
  ],
  sources: [
    study(
      "MacDougall et al., Canadian Journal of Applied Physiology, 1995.",
      "The time course for elevated muscle protein synthesis following heavy resistance exercise",
    ),
    study(
      "Bartolomei et al., European Journal of Applied Physiology, 2017.",
      "Comparison of the recovery response from high-intensity and high-volume resistance exercise in trained men",
    ),
    study(
      "Schoenfeld, Grgic et Krieger, Journal of Sports Sciences, 2019.",
      "How many times per week should a muscle be trained to maximize muscle hypertrophy? A systematic review and meta-analysis of studies examining the effects of resistance training frequency",
    ),
  ],
  related: ["restDays", "soreness", "sleep"],
};
