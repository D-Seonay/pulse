import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const restDaysEn: Guide = {
  key: "restDays",
  locale: "en",
  slug: "rest-days-between-workouts",
  title: "How many rest days do you need between workouts?",
  metaTitle: "How many rest days between workouts?",
  description:
    "About 48 hours between hard sessions for the same muscle, and at least one day off a week. The rules of thumb, and the signs you need more rest.",
  answer:
    "Leave about 48 hours between two hard sessions that work the same muscles, and keep at least one day a week without lifting. You can train several days in a row if you alternate muscle groups.",
  ogTitle: ["How many", "rest days?"],
  published: "2026-12-11",
  updated: "2026-12-12",
  minutes: 6,
  sections: [
    {
      id: "between-sessions",
      title: "Muscle is built between sessions",
      content: (
        <>
          <p>
            A workout doesn&apos;t grow the muscle on the spot: it tires it out and sends it a signal. The building comes
            afterwards. In humans, muscle protein synthesis stays raised for one to two days after a heavy session.
            That&apos;s when, especially during sleep, the muscle repairs and gets stronger.
          </p>
          <p>
            Coming back too soon to a muscle that is still tired means training lighter, with sloppier form, for no extra
            gain. On the other hand, waiting a week between two sessions for the same muscle lets chances to progress slip
            by.
          </p>
        </>
      ),
    },
    {
      id: "48-hours",
      title: "The 48-hour rule of thumb",
      content: (
        <>
          <p>
            The American College of Sports Medicine recommends at least 48 hours between two sessions that train the same
            muscle group. It&apos;s a starting point, which shifts with:
          </p>
          <ul>
            <li>
              <strong>volume</strong>: 12 sets of legs need more rest than 4 sets of calves;
            </li>
            <li>
              <strong>the type of effort</strong>: slow lowering phases and new exercises cause more{" "}
              <Link href="/en/guides/working-out-while-sore">soreness</Link>;
            </li>
            <li>
              <strong>your sleep, stress and age</strong>: they change how fast you recover from one week to the next.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "examples",
      title: "Three sample weeks",
      content: (
        <>
          <p>These three splits all keep 48 hours for each muscle:</p>
          <div className="guide-table">
            <table>
              <caption>Sample training weeks</caption>
              <thead>
                <tr>
                  <th scope="col">Program</th>
                  <th scope="col">Training days</th>
                  <th scope="col">Days without lifting</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Full body, 3 days</th>
                  <td>Monday, Wednesday, Friday</td>
                  <td>4</td>
                </tr>
                <tr>
                  <th scope="row">Upper / lower, 4 days</th>
                  <td>Monday upper, Tuesday lower, Thursday upper, Friday lower</td>
                  <td>3</td>
                </tr>
                <tr>
                  <th scope="row">Push / pull / legs, 6 days</th>
                  <td>Push, pull, legs, push, pull, legs</td>
                  <td>1</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            The more training days you have, the more reasonable each one must stay. Six sessions a week only work if the
            volume for each muscle stays within{" "}
            <Link href="/en/guides/sets-per-muscle-per-week">10 to 20 sets a week</Link>.
          </p>
        </>
      ),
    },
    {
      id: "signs",
      title: "Signs you need more rest",
      content: (
        <>
          <p>One of these signs alone doesn&apos;t mean much. Several at once, a few days in a row, do:</p>
          <ul>
            <li>your weights or reps drop over several sessions;</li>
            <li>your soreness lasts more than three or four days;</li>
            <li>
              your <Link href="/en/guides/resting-heart-rate-recovery">resting heart rate</Link> is higher than usual
              several mornings in a row;
            </li>
            <li>
              your <Link href="/en/guides/apple-watch-hrv">heart rate variability (HRV)</Link> stays below your normal;
            </li>
            <li>you sleep badly, you don&apos;t feel like training any more, your joints ache.</li>
          </ul>
          <p>
            If so, go lighter for a few days: fewer sets, slightly lower weights, or one more rest day. A lighter week
            costs you nothing.
          </p>
        </>
      ),
    },
    {
      id: "active-rest",
      title: "Resting doesn't mean doing nothing",
      content: (
        <>
          <p>
            A day without lifting can be a day of walking, easy cycling or mobility. Light movement doesn&apos;t get in the
            way of recovery, and many people feel less stiff the next day.
          </p>
          <p>
            The rest of recovery happens outside the gym: getting enough sleep (see{" "}
            <Link href="/en/guides/sleep-and-muscle-growth">sleep and muscle growth</Link>) and eating enough protein. For
            building muscle, research puts the useful ceiling at around 1.6 g of protein per kilogram of body weight per
            day (about 0.7 g per pound).
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: your night decides when to rest",
    text: "Every morning, Pulse compares your sleep, HRV and resting heart rate with your normal. On an Optimal day, the planned workout stays as it is; on a Normal day, only the rests get 15 seconds longer. On a Moderate fatigue day, it gets lighter: about 20% fewer sets, effort capped at RPE 7.5 and longer rests. When you're Overreached, Pulse offers 20 minutes of mobility or rest, your choice.",
  },
  faq: [
    {
      question: "Can you lift weights every day?",
      answer:
        "Yes, if you switch muscles from one day to the next and the volume for each muscle stays reasonable. Still keep at least one day a week without training, and ease off if your weights drop.",
    },
    {
      question: "Should you wait until soreness is gone?",
      answer:
        "Not necessarily. Mild soreness doesn't rule out a session, especially for other muscles. If it's severe in the muscle you planned to train, move the session or make it lighter.",
    },
    {
      question: "Does taking a week off make you lose muscle?",
      answer:
        "No. One to two weeks off don't cost you any noticeable muscle, and strength comes back quickly when you return. Just start a little lighter in your first session back.",
    },
  ],
  sources: [
    study(
      "Garber et al., Medicine & Science in Sports & Exercise, 2011 (American College of Sports Medicine position stand).",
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
