import Link from "next/link";
import { study } from "./sources";
import type { Guide } from "./types";

export const courbatures: Guide = {
  slug: "courbatures-entrainement",
  title: "S'entraîner avec des courbatures : bonne ou mauvaise idée ?",
  metaTitle: "S'entraîner avec des courbatures ?",
  description:
    "Les courbatures culminent 24 à 72 heures après la séance. Quand tu peux t'entraîner quand même, quand il vaut mieux attendre, et ce qu'elles ne disent pas.",
  answer:
    "Avec des courbatures légères, tu peux t'entraîner : travaille d'autres muscles, ou les mêmes plus léger. Avec des courbatures fortes, qui gênent le mouvement, laisse ce muscle tranquille un ou deux jours. Et une séance sans courbatures n'est pas une séance ratée.",
  ogTitle: ["Muscu avec", "des courbatures ?"],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 5,
  sections: [
    {
      id: "origine",
      title: "D'où viennent les courbatures",
      content: (
        <>
          <p>
            Les courbatures, ou douleurs musculaires d&apos;apparition retardée, viennent de petites lésions des fibres et de
            l&apos;inflammation qui suit. Elles apparaissent surtout après un exercice nouveau, une reprise, ou des mouvements
            freinés : la descente d&apos;un squat, le retour d&apos;un curl, la course en descente.
          </p>
          <p>
            Ce n&apos;est pas de l&apos;acide lactique : le lactate produit pendant l&apos;effort est éliminé en une heure
            environ. Les courbatures, elles, arrivent quelques heures après la séance, culminent{" "}
            <strong>entre 24 et 72 heures</strong> et disparaissent en général en 5 à 7 jours.
          </p>
        </>
      ),
    },
    {
      id: "progres",
      title: "Des courbatures ne veulent pas dire des progrès",
      content: (
        <>
          <p>
            Après quelques séances du même exercice, les courbatures diminuent fortement : le muscle s&apos;est protégé.
            C&apos;est l&apos;effet de la répétition, bien décrit dans les études. Ça ne veut pas dire que la séance marche
            moins bien.
          </p>
          <p>
            Les courbatures ne sont pas un bon indicateur de prise de muscle. Pour juger une séance, regarde plutôt tes
            charges et tes répétitions d&apos;une semaine à l&apos;autre : c&apos;est le principe de la{" "}
            <Link href="/guides/surcharge-progressive">surcharge progressive</Link>.
          </p>
        </>
      ),
    },
    {
      id: "quand",
      title: "Quand tu peux t'entraîner quand même",
      content: (
        <>
          <div className="guide-table">
            <table>
              <caption>Courbatures et séance du jour</caption>
              <thead>
                <tr>
                  <th scope="col">Courbatures</th>
                  <th scope="col">Ce que tu ressens</th>
                  <th scope="col">Ce que tu peux faire</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Légères</th>
                  <td>Sensibles au toucher, elles passent à l&apos;échauffement</td>
                  <td>La séance prévue</td>
                </tr>
                <tr>
                  <th scope="row">Marquées</th>
                  <td>Elles gênent l&apos;amplitude, tu te sens moins fort</td>
                  <td>D&apos;autres muscles, ou les mêmes plus léger</td>
                </tr>
                <tr>
                  <th scope="row">Fortes</th>
                  <td>Elles gênent la marche, l&apos;escalier, le sommeil</td>
                  <td>Repos actif : marche, vélo léger, mobilité</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Pendant les courbatures, la force du muscle touché baisse souvent de quelques jours. Forcer à tout prix une charge
            lourde sur un muscle très courbaturé, c&apos;est surtout risquer une technique moins propre.
          </p>
        </>
      ),
    },
    {
      id: "aide",
      title: "Ce qui aide, et ce qui n'aide pas",
      content: (
        <>
          <ul>
            <li>
              <strong>Bouger doucement</strong> soulage sur le moment : un échauffement, une marche, un peu de vélo.
            </li>
            <li>
              <strong>Le massage</strong> fait partie des méthodes qui réduisent le mieux les courbatures dans les études.
            </li>
            <li>
              <strong>Bien dormir</strong> reste la base de la récupération (voir{" "}
              <Link href="/guides/sommeil-et-musculation">sommeil et musculation</Link>).
            </li>
            <li>
              <strong>Progresser par paliers</strong> : un exercice nouveau, commence-le léger pour limiter les courbatures des
              premières séances.
            </li>
          </ul>
          <p>
            Les étirements, eux, ne préviennent pas les courbatures : une revue Cochrane ne trouve qu&apos;un effet
            négligeable. Et ne prends pas de médicament pour pouvoir t&apos;entraîner malgré la douleur.
          </p>
        </>
      ),
    },
    {
      id: "alerte",
      title: "Quand ce ne sont plus des courbatures",
      content: (
        <>
          <p>Ces signes ne relèvent pas des courbatures et demandent un avis médical :</p>
          <ul>
            <li>une douleur vive, précise, apparue pendant l&apos;effort ;</li>
            <li>une douleur dans une articulation plutôt que dans le muscle ;</li>
            <li>une douleur qui ne baisse pas après une semaine ;</li>
            <li>
              un muscle très gonflé, une faiblesse inhabituelle ou des urines foncées après une séance très dure :{" "}
              <strong>consulte un médecin rapidement</strong>.
            </li>
          </ul>
        </>
      ),
    },
  ],
  pulse: {
    title: "Dans Pulse : tes courbatures comptent",
    text: "Le check-in du matin te demande où en sont tes courbatures et douleurs. Une douleur aiguë bloque toute hausse de charge ce jour-là ; sans montre, des courbatures marquées la bloquent aussi. Le journal du soir a un tag Courbatures : après quelques soirées, Pulse te montre ce qu'elles changent à tes lendemains.",
  },
  faq: [
    {
      question: "Les courbatures, c'est de l'acide lactique ?",
      answer:
        "Non. Le lactate produit pendant l'effort est éliminé en une heure environ. Les courbatures viennent de petites lésions des fibres et de l'inflammation qui suit, surtout après des mouvements nouveaux ou freinés.",
    },
    {
      question: "Pourquoi je n'ai plus de courbatures après mes séances ?",
      answer:
        "Parce que ton corps s'est habitué à l'exercice : c'est l'effet de la répétition. Ça ne veut pas dire que la séance est moins efficace. Pour juger, regarde tes charges et tes répétitions, pas tes courbatures.",
    },
    {
      question: "Combien de temps durent les courbatures ?",
      answer:
        "Elles apparaissent quelques heures après la séance, culminent entre 24 et 72 heures et disparaissent en général en 5 à 7 jours.",
    },
  ],
  sources: [
    study(
      "Cheung, Hume et Maxwell, Sports Medicine, 2003.",
      "Delayed onset muscle soreness: treatment strategies and performance factors",
    ),
    study(
      "McHugh, Scandinavian Journal of Medicine & Science in Sports, 2003.",
      "Recent advances in the understanding of the repeated bout effect: the protective effect against muscle damage from a single bout of eccentric exercise",
    ),
    study(
      "Herbert, de Noronha et Kamper, Cochrane Database of Systematic Reviews, 2011.",
      "Stretching to prevent or reduce muscle soreness after exercise",
    ),
    study(
      "Dupuy et al., Frontiers in Physiology, 2018.",
      "An Evidence-Based Approach for Choosing Post-exercise Recovery Techniques to Reduce Markers of Muscle Damage, Soreness, Fatigue, and Inflammation: A Systematic Review With Meta-Analysis",
    ),
  ],
  related: ["jours-de-repos-musculation", "surcharge-progressive", "sommeil-et-musculation"],
};
