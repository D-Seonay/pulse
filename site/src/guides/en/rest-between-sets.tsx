import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const restBetweenSetsEn: Guide = {
  key: "restBetweenSets",
  locale: "en",
  slug: "rest-between-sets",
  title: "How long should you rest between sets?",
  metaTitle: "How long to rest between sets?",
  description:
    "2 to 3 minutes on big lifts, 1 to 2 minutes on small ones: what the research says about rest time between sets, depending on your goal.",
  answer:
    "Rest 2 to 3 minutes between sets of a big lift (squat, bench press, row) and 1 to 2 minutes on a small exercise (curl, lateral raise). For pure strength, go up to 3 to 5 minutes. The right rest is the one that lets you do almost as many reps on the next set.",
  ogTitle: ["How long to rest", "between sets?"],
  published: "2026-12-12",
  updated: "2026-12-12",
  minutes: 6,
  sections: [
    {
      id: "what-rest-does",
      title: "What rest between sets is for",
      content: (
        <>
          <p>
            A heavy set uses up part of the muscle&apos;s quick energy and tires the nervous system. Resting refills it before
            the next set. That energy comes back within a few minutes: the longer you wait, the more the next set looks like
            the first.
          </p>
          <p>
            That&apos;s where it all happens. With too short a rest, you do fewer reps, or you have to drop the weight. Over
            three or four sets, that adds up to a lot less work for the muscle. With too long a rest, you don&apos;t lose any
            muscle, but your workout drags on for no extra gain.
          </p>
        </>
      ),
    },
    {
      id: "research",
      title: "What the research says",
      content: (
        <>
          <p>
            For a long time, short rests (30 to 60 seconds) were recommended for building muscle, on the idea that the
            built-up fatigue helped. More recent studies point the other way.
          </p>
          <p>
            In 2016, a team followed 21 already-trained men for eight weeks, on the same programme but with two rest times: 1
            minute or 3 minutes. The 3-minute group gained more strength on the squat and bench press, and more muscle at the
            front of the thighs. The simplest explanation: with more rest, you do more reps on every set, so more work over
            the workout.
          </p>
          <p>Two reviews, which pool the studies on the subject, add some nuance:</p>
          <ul>
            <li>
              <strong>for muscle growth</strong>, rest length makes little difference in beginners, and longer rests seem a
              little better in trained lifters;
            </li>
            <li>
              <strong>for strength</strong>, you still progress with short rests, but beyond 2 minutes the gains are larger
              in people who have been training for a long time.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "by-goal",
      title: "Rules of thumb by goal",
      content: (
        <>
          <p>These times are starting points, to adjust to how you feel:</p>
          <div className="guide-table">
            <table>
              <caption>Rest time between two sets</caption>
              <thead>
                <tr>
                  <th scope="col">Goal or exercise</th>
                  <th scope="col">Reps per set</th>
                  <th scope="col">Rest</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Strength, very heavy sets</th>
                  <td>1 to 5</td>
                  <td>3 to 5 min</td>
                </tr>
                <tr>
                  <th scope="row">Muscle, big lifts (squat, bench press, row)</th>
                  <td>6 to 12</td>
                  <td>2 to 3 min</td>
                </tr>
                <tr>
                  <th scope="row">Muscle, small exercises (curls, raises, calves)</th>
                  <td>8 to 15</td>
                  <td>1 to 2 min</td>
                </tr>
                <tr>
                  <th scope="row">Muscular endurance, circuits</th>
                  <td>15 or more</td>
                  <td>30 s to 1 min</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            Warm-up sets, which are lighter, need less: a minute is usually enough. And the number of sets matters as much as
            the rest (see <Link href="/en/guides/sets-per-muscle-per-week">how many sets per muscle per week</Link>).
          </p>
        </>
      ),
    },
    {
      id: "when-to-go",
      title: "Knowing when to go again",
      content: (
        <>
          <p>Rather than following the timer to the second, ask yourself three questions before you start again:</p>
          <ul>
            <li>
              <strong>have you got your breath back?</strong> If you&apos;re still out of breath, your set will be shorter;
            </li>
            <li>
              <strong>can you do almost as many reps?</strong> Losing one or two reps from one set to the next is normal;
              losing four means the rest was too short;
            </li>
            <li>
              <strong>was the set close to failure?</strong> The nearer you got to your limit, the more rest you need.
            </li>
          </ul>
          <p>
            Keep the same rest from one workout to the next on a given exercise. Otherwise, you can&apos;t tell whether you
            got stronger or just rested longer. That&apos;s what keeps{" "}
            <Link href="/en/guides/progressive-overload">progressive overload</Link> easy to read.
          </p>
        </>
      ),
    },
    {
      id: "save-time",
      title: "Saving time without losing work",
      content: (
        <>
          <p>
            Three minutes between every set soon makes a workout long. To keep rests long enough without spending all evening
            in the gym:
          </p>
          <ul>
            <li>
              <strong>supersets</strong>: pair two exercises that don&apos;t work the same muscles (a pull and a press, for
              example), then rest. Each muscle rests while the other one works;
            </li>
            <li>
              <strong>short rests on small exercises</strong>: save the long breaks for the big lifts, where they count the
              most;
            </li>
            <li>
              <strong>no phone between sets</strong>: that&apos;s often where 2 minutes turn into 6.
            </li>
          </ul>
          <p>
            If you keep needing longer and longer rests to finish your sets, the problem may not be the timer but your
            fatigue from the last few days. If so, look at your{" "}
            <Link href="/en/guides/rest-days-between-workouts">rest days between workouts</Link> instead.
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: a rest timer for every exercise",
    text: "In a live workout, completing a set starts that exercise's rest timer (60 s after a warm-up set). Every exercise has its own rest, which you can change in your routine. While you rest, you can add or take off 30 seconds, or skip it; a notification and the Live Activity tell you when it's over and what the next set is. Your morning recovery counts too: rests are 15 s longer on a Normal day and 45 s longer on a Moderate fatigue day.",
  },
  faq: [
    {
      question: "Is one minute of rest enough to build muscle?",
      answer:
        "On small exercises, often yes. On big lifts like the squat or bench press, one minute is usually too short to do as many reps again: aim for 2 to 3 minutes instead.",
    },
    {
      question: "Should you rest longer when you're tired?",
      answer:
        "Yes, it's a simple way to make a workout lighter without changing the programme. If the fatigue lasts several days, longer rests are no longer enough: take a rest day or make your week lighter.",
    },
    {
      question: "Can you rest too long between sets?",
      answer:
        "Not for your muscles, but for your schedule. Beyond 4 or 5 minutes, the next set is hardly any better and the workout drags on. If you need that long on a small exercise, the weight may be too heavy for that day.",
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
