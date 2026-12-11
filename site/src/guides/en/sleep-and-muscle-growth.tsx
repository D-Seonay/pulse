import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const sleepEn: Guide = {
  key: "sleep",
  locale: "en",
  slug: "sleep-and-muscle-growth",
  title: "Sleep and muscle growth: how many hours do you need?",
  metaTitle: "How much sleep do you need to build muscle?",
  description:
    "At least 7 hours a night, closer to 8 when you train hard. What short sleep costs your muscles, and how to sleep better when you lift.",
  answer:
    "Aim for at least 7 hours of sleep a night, and closer to 8 if you train hard. One short night won't wreck your progress, but short sleep night after night lowers your strength, your drive and how much muscle you build.",
  ogTitle: ["Your night decides", "your workout."],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 7,
  sections: [
    {
      id: "how-many-hours",
      title: "How many hours of sleep",
      content: (
        <>
          <p>
            The American Academy of Sleep Medicine and the Sleep Research Society recommend that adults sleep{" "}
            <strong>at least 7 hours a night</strong>, on a regular basis. People who train often need more: in a
            Stanford study, college basketball players who extended their nights for several weeks sprinted faster and
            shot better.
          </p>
          <p>
            The right number for you is the one that lets you wake up without an alarm at the weekend and get through the
            early afternoon without a slump. If you sleep 6 hours on weeknights and 9 on Saturday, you are short on sleep.
          </p>
        </>
      ),
    },
    {
      id: "what-it-costs",
      title: "What short sleep costs your muscles",
      content: (
        <ul>
          <li>
            <strong>Less muscle building</strong>: in a 2021 study, a single night without sleep cut muscle protein
            synthesis by 18%, with more cortisol and less testosterone the next day.
          </li>
          <li>
            <strong>Less strength across the session</strong>: after short nights, repeated sets suffer more than a single
            maximal effort.
          </li>
          <li>
            <strong>Effort feels harder</strong>: the same weight feels heavier, and you stop earlier.
          </li>
          <li>
            <strong>More injuries</strong>: in young athletes, sleeping less than 8 hours was linked to more injuries.
          </li>
        </ul>
      ),
    },
    {
      id: "deep-sleep",
      title: "Deep sleep, and what your watch measures",
      content: (
        <>
          <p>
            A night runs through cycles of about 90 minutes: core (light) sleep, deep sleep and REM sleep. Deep sleep is
            packed into the first part of the night, and that is when most growth hormone is released. Going to bed late
            cuts into the most restorative part first.
          </p>
          <p>
            Watches estimate these stages from movement and heart rate. The estimate is useful to follow a trend, less so to
            judge one night to the minute.
          </p>
        </>
      ),
    },
    {
      id: "sleep-better",
      title: "How to sleep better when you train",
      content: (
        <ul>
          <li>
            <strong>Keep regular hours</strong>, weekends included: it is the simplest lever.
          </li>
          <li>
            <strong>Keep caffeine to the morning or early afternoon</strong>: a large dose six hours before bed already
            shortens the night. That includes pre-workout and energy drinks.
          </li>
          <li>
            <strong>Little or no alcohol</strong>: it helps you fall asleep but breaks up the second half of the night and
            pushes up your <Link href="/en/guides/resting-heart-rate-recovery">resting heart rate</Link>.
          </li>
          <li>
            <strong>Evening training is fine, just not right before bed</strong>: an evening session doesn&apos;t hurt most
            people&apos;s sleep, except a very hard effort that ends less than an hour before bedtime.
          </li>
          <li>
            <strong>A cool, dark, quiet bedroom</strong>, and screens put away a little before.
          </li>
        </ul>
      ),
    },
    {
      id: "after-a-bad-night",
      title: "After a bad night: train or not?",
      content: (
        <>
          <p>
            After one bad night, you can train. Keep the planned workout, but don&apos;t chase a PR: fewer sets and a little
            more rest between them. A 20 to 30 minute nap in the early afternoon helps.
          </p>
          <p>
            After several short nights, especially if your <Link href="/en/guides/apple-watch-hrv">HRV</Link> drops at the
            same time, make the week genuinely lighter. Adding sets won&apos;t make up for missing sleep (see{" "}
            <Link href="/en/guides/sets-per-muscle-per-week">how many sets per muscle</Link>).
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: your night decides your workout",
    text: "Sleep makes up 25% of the recovery score: how long you slept and, when your watch writes it to Apple Health, how much of it was deep sleep. The Night screen shows your sleep stages. Set a sleep goal and Pulse works out your bedtime and can remind you every evening. The evening journal (alcohol, late caffeine, screens, late meal…) then shows you what weighs on your nights.",
  },
  faq: [
    {
      question: "Is 6 hours of sleep enough to build muscle?",
      answer:
        "You can progress on 6 hours, but less well: repeated short sleep reduces muscle building and strength. If you can't sleep longer at night, a 20 to 30 minute nap helps.",
    },
    {
      question: "Should you avoid working out in the evening?",
      answer:
        "Not as a rule. An evening session doesn't hurt most people's sleep, except a very hard effort that ends less than an hour before bedtime.",
    },
    {
      question: "Does an evening pre-workout hurt your sleep?",
      answer:
        "Often, yes. Caffeine stays active for hours: a large dose six hours before bed can already shorten the night. If you train in the evening, pick a caffeine-free version.",
    },
  ],
  sources: [
    study(
      "Watson et al., Sleep, 2015 (American Academy of Sleep Medicine and Sleep Research Society).",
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
      "Stutz, Eiholzer and Spengler, Sports Medicine, 2019.",
      "Effects of Evening Exercise on Sleep in Healthy Participants: A Systematic Review and Meta-Analysis",
    ),
    study(
      "Milewski et al., Journal of Pediatric Orthopaedics, 2014.",
      "Chronic lack of sleep is associated with increased sports injuries in adolescent athletes",
    ),
  ],
  related: ["hrv", "restingHeartRate", "restDays"],
};
