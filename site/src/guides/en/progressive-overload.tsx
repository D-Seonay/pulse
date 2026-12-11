import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const progressiveOverloadEn: Guide = {
  key: "progressiveOverload",
  locale: "en",
  slug: "progressive-overload",
  title: "Progressive overload: how to add weight in the gym",
  metaTitle: "Progressive overload: how to add weight",
  description:
    "To keep progressing, do a little more than last time. Double progression explained simply: when to add reps, when to add weight, and how much.",
  answer:
    "Pick a rep range, for example 8 to 12. Add reps from one session to the next; when all your sets reach the top of the range with good form, add the smallest weight jump you can and start again from the bottom. That's double progression.",
  ogTitle: ["A little more", "than last time."],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 6,
  sections: [
    {
      id: "principle",
      title: "The principle",
      content: (
        <>
          <p>
            Your body adapts to what you ask of it. Once adapted, the same workout no longer gives it a reason to change. To
            keep progressing, you have to ask a little more of it, step by step: that&apos;s progressive overload.
          </p>
          <p>
            &quot;More&quot; can mean more weight, more reps, more{" "}
            <Link href="/en/guides/sets-per-muscle-per-week">sets</Link>, a fuller range of motion or a more controlled
            lowering phase. The two easiest levers to track are reps and weight.
          </p>
        </>
      ),
    },
    {
      id: "double-progression",
      title: "Double progression, step by step",
      content: (
        <>
          <p>
            Take a bench press for 3 sets of 8 to 12 reps at 60 kg (about 135 lb). You add reps until all your sets reach 12,
            then you add weight:
          </p>
          <div className="guide-table">
            <table>
              <caption>A double progression on the bench press</caption>
              <thead>
                <tr>
                  <th scope="col">Session</th>
                  <th scope="col">Weight</th>
                  <th scope="col">Reps</th>
                  <th scope="col">Next</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">1</th>
                  <td>60 kg</td>
                  <td>12, 10, 9</td>
                  <td>Same weight</td>
                </tr>
                <tr>
                  <th scope="row">2</th>
                  <td>60 kg</td>
                  <td>12, 11, 10</td>
                  <td>Same weight</td>
                </tr>
                <tr>
                  <th scope="row">3</th>
                  <td>60 kg</td>
                  <td>12, 12, 12</td>
                  <td>+2.5 kg</td>
                </tr>
                <tr>
                  <th scope="row">4</th>
                  <td>62.5 kg</td>
                  <td>10, 9, 8</td>
                  <td>Work back up to 12</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Adding a rep is already progress. The weight only goes up once the range is filled, which keeps you from climbing
            too fast and losing form.
          </p>
        </>
      ),
    },
    {
      id: "how-much",
      title: "How much weight to add",
      content: (
        <>
          <ul>
            <li>
              <strong>The smallest jump available</strong>: 2.5 kg in total on a barbell (1.25 kg a side), or 5 lb (2.5 lb a
              side); 1 to 2 kg, or 2.5 to 5 lb, per dumbbell.
            </li>
            <li>
              <strong>More on big lower-body lifts</strong> (squat, deadlift), less on isolation exercises (lateral raises,
              curls).
            </li>
            <li>
              <strong>A benchmark</strong>: the American College of Sports Medicine guidelines suggest a 2 to 10% increase
              once you go past your range.
            </li>
          </ul>
          <p>If your form breaks down at the new weight, go back down: the clean rep counts, not the number.</p>
        </>
      ),
    },
    {
      id: "reps-in-reserve",
      title: "Keep reps in reserve",
      content: (
        <>
          <p>
            You don&apos;t need to go to failure on every set. Recent studies show that stopping close to failure gives
            similar gains, with less fatigue. To measure it, people talk about reps in reserve or RPE (rating of perceived
            exertion, out of 10):
          </p>
          <ul>
            <li>
              <strong>RPE 10</strong>: no way to do another rep.
            </li>
            <li>
              <strong>RPE 9</strong>: one rep left.
            </li>
            <li>
              <strong>RPE 8</strong>: two reps left. A good zone for most sets.
            </li>
            <li>
              <strong>RPE 7 or less</strong>: the set was easy, the weight can go up faster.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "plateau",
      title: "When you hit a plateau",
      content: (
        <>
          <p>If a lift hasn&apos;t moved for three or four weeks:</p>
          <ul>
            <li>
              check your recovery first: <Link href="/en/guides/sleep-and-muscle-growth">your sleep</Link>, your protein
              (around 1.6 g per kilogram per day, about 0.7 g per pound) and your{" "}
              <Link href="/en/guides/rest-days-between-workouts">rest days</Link>;
            </li>
            <li>drop the weight by about 10% and work back up with double progression;</li>
            <li>or switch variations for a few weeks (dumbbells instead of the bar, a different grip);</li>
            <li>and don&apos;t add weight on days when you slept badly or feel drained.</li>
          </ul>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: double progression, set by set",
    text: "Pulse compares each set with the same set last time and suggests today's weight and reps, in kilograms or pounds. After a weight increase, it works out the reps that match what you did before: 80 kg × 12 becomes 82.5 kg × 10. An easy set (RPE 7 or less) makes it climb faster; a very hard set at the top of the range makes it hold the weight once, to confirm. The weight only goes up on days when your recovery is Normal or Optimal, and Pulse spots a lift that has stalled.",
  },
  faq: [
    {
      question: "Should you add weight every session?",
      answer:
        "No. Adding a rep is already progress. The weight goes up once all your sets reach the top of your range: depending on the exercise, that can take one or several sessions.",
    },
    {
      question: "Should you go to failure on every set?",
      answer:
        "No. Stopping one to three reps short of failure gives most of the gains, with less fatigue and less risk of your form breaking down.",
    },
    {
      question: "I've been stuck for weeks: what should I do?",
      answer:
        "Check your sleep, protein and rest days first. Then drop the weight by about 10% and work back up gradually, or switch to a variation of the exercise for a few weeks.",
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
  related: ["setsPerMuscle", "restDays", "soreness"],
};
