import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const setsPerMuscleEn: Guide = {
  key: "setsPerMuscle",
  locale: "en",
  slug: "sets-per-muscle-per-week",
  title: "How many sets per muscle per week to build muscle?",
  metaTitle: "How many sets per muscle per week?",
  description:
    "What the research suggests: 10 to 20 sets per muscle per week. How to count your sets, spread them over the week and know when to add more.",
  answer:
    "For most people, 10 to 20 hard sets per muscle per week, spread over at least two sessions. Start at the low end, and only add sets if you stop progressing while recovering well.",
  ogTitle: ["How many sets", "per muscle?"],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 6,
  sections: [
    {
      id: "rule-of-thumb",
      title: "The rule of thumb: 10 to 20 sets a week",
      content: (
        <>
          <p>
            Training volume is the number of hard sets a muscle gets in a week. It is one of the best-studied levers for
            building muscle. A 2017 meta-analysis, which pools the studies on the subject, finds a clear relationship: more
            sets build more muscle on average, and programs with 10 or more sets a week do better than those with fewer
            than 5.
          </p>
          <p>
            The gains don&apos;t climb forever. Between 10 and 20 sets, most people progress well. Beyond that, the benefit
            becomes uncertain while fatigue keeps rising. Hence the rule of thumb most coaches use:{" "}
            <strong>10 to 20 sets per muscle per week</strong>.
          </p>
          <p>
            If you are a beginner, you don&apos;t need that much. In the first months, 6 to 10 sets per muscle are enough to
            progress fast, because every stimulus is new to your body. Raise the volume when progress slows down.
          </p>
        </>
      ),
    },
    {
      id: "what-counts",
      title: "What counts as a set",
      content: (
        <>
          <p>Not all sets are equal. For this count, a set counts when:</p>
          <ul>
            <li>
              it is a <strong>working set</strong>: warm-up sets don&apos;t count;
            </li>
            <li>
              it is taken <strong>close to failure</strong>, one to three reps short of not being able to do another one
              (see the guide on <Link href="/en/guides/progressive-overload">progressive overload</Link>);
            </li>
            <li>
              the muscle is <strong>really working</strong> in the exercise.
            </li>
          </ul>
          <p>
            That last point takes a little method. A bench press mostly works the chest, but also the triceps and the front
            of the shoulders. A simple convention: count a full set for the main muscle and half a set for the muscles that
            help. Three sets of bench press therefore make 3 sets for the chest and 1.5 sets for the triceps.
          </p>
        </>
      ),
    },
    {
      id: "spread",
      title: "Spreading your sets over the week",
      content: (
        <>
          <p>
            With the same volume, training a muscle once or three times a week gives similar results. But spreading helps in
            practice: 16 sets of chest in one session is too many for the last ones to be any good. Many coaches cap it at
            around 8 to 10 sets per muscle per session, and prefer hitting each muscle at least twice a week.
          </p>
          <div className="guide-table">
            <table>
              <caption>Example: a 4-day upper / lower program</caption>
              <thead>
                <tr>
                  <th scope="col">Muscle</th>
                  <th scope="col">Sessions per week</th>
                  <th scope="col">Sets per session</th>
                  <th scope="col">Total</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Chest</th>
                  <td>2</td>
                  <td>6</td>
                  <td>12</td>
                </tr>
                <tr>
                  <th scope="row">Back</th>
                  <td>2</td>
                  <td>7</td>
                  <td>14</td>
                </tr>
                <tr>
                  <th scope="row">Quads</th>
                  <td>2</td>
                  <td>6</td>
                  <td>12</td>
                </tr>
                <tr>
                  <th scope="row">Hamstrings</th>
                  <td>2</td>
                  <td>5</td>
                  <td>10</td>
                </tr>
                <tr>
                  <th scope="row">Side delts</th>
                  <td>2</td>
                  <td>4</td>
                  <td>8 + help from presses</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Leave about 48 hours between two hard sessions for the same muscle. The guide{" "}
            <Link href="/en/guides/rest-days-between-workouts">how many rest days between workouts</Link> gives complete
            sample weeks.
          </p>
        </>
      ),
    },
    {
      id: "adjust",
      title: "When to add sets, and when to cut them",
      content: (
        <>
          <p>
            The right volume is the one you recover from and that keeps you progressing. It differs from one person to
            another, and for you from one period to another.
          </p>
          <ul>
            <li>
              <strong>Add two sets a week</strong> for the muscle in question if your weights and reps haven&apos;t moved
              for three or four weeks, while you sleep well and recover from one session to the next.
            </li>
            <li>
              <strong>Cut about a third of your sets</strong> for a week if your performance drops, if your soreness lasts
              more than three days or if your nights get worse.
            </li>
          </ul>
          <p>
            Adding volume to make up for poor recovery is the most common mistake. If you sleep six hours, extra sets
            won&apos;t help: <Link href="/en/guides/sleep-and-muscle-growth">sleep</Link> comes first.
          </p>
        </>
      ),
    },
    {
      id: "mistakes",
      title: "Common mistakes",
      content: (
        <ul>
          <li>Counting warm-up sets, or sets taken very far from failure.</li>
          <li>Giving arms 25 sets and legs 6: look at the total for each muscle, not for each session.</li>
          <li>Changing programs every two weeks: volume can only be judged over several weeks.</li>
          <li>Forgetting the muscles that help: your triceps already work in all your presses.</li>
        </ul>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: your sets this week, muscle by muscle",
    text: "Each muscle's page shows your sets over the last 7 days against the rule of thumb of 10 to 20, and the exercises where it works as the main muscle or as a helper. On days when your recovery is low, Pulse cuts about 20% of the workout's sets instead of letting you push through.",
  },
  faq: [
    {
      question: "Do warm-up sets count?",
      answer:
        "No. Only working sets, taken close to failure (one to three reps short of not being able to do another), count toward the 10 to 20 sets a week.",
    },
    {
      question: "Should a beginner do more sets?",
      answer:
        "No, if anything fewer. In the first months, 6 to 10 sets per muscle per week are enough to progress. Raise the volume when progress slows down.",
    },
    {
      question: "Are more than 20 sets a week better?",
      answer:
        "Not necessarily. Beyond 20 sets, the gain becomes uncertain while fatigue keeps rising. For most people, quality sets within the range beat extra volume.",
    },
  ],
  sources: [
    study(
      "Schoenfeld, Ogborn and Krieger, Journal of Sports Sciences, 2017.",
      "Dose-response relationship between weekly resistance training volume and increases in muscle mass: A systematic review and meta-analysis",
    ),
    study(
      "Schoenfeld, Ogborn and Krieger, Sports Medicine, 2016.",
      "Effects of Resistance Training Frequency on Measures of Muscle Hypertrophy: A Systematic Review and Meta-Analysis",
    ),
    study(
      "Schoenfeld, Grgic and Krieger, Journal of Sports Sciences, 2019.",
      "How many times per week should a muscle be trained to maximize muscle hypertrophy? A systematic review and meta-analysis of studies examining the effects of resistance training frequency",
    ),
  ],
  related: ["progressiveOverload", "restDays", "soreness"],
};
