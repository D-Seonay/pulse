import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const restingHeartRateEn: Guide = {
  key: "restingHeartRate",
  locale: "en",
  slug: "resting-heart-rate-recovery",
  title: "Resting heart rate: what it says about your recovery",
  metaTitle: "Resting heart rate and recovery",
  description:
    "Your resting heart rate goes up when you're tired, getting sick or after a night of drinking. How to track it, what moves it, and when to back off.",
  answer:
    "Resting heart rate is one of the simplest signs of fatigue. A few beats above your normal, several mornings in a row, often means you're not recovering well, you're coming down with something, or last night took its toll. Compare it with your own average, not with other people's numbers.",
  ogTitle: ["Your heart at rest", "says a lot."],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 5,
  sections: [
    {
      id: "what-it-is",
      title: "What resting heart rate is",
      content: (
        <>
          <p>
            It is the number of beats per minute when you are completely at rest. For adults, the usual range is 60 to 100
            beats per minute, and often lower in people who do endurance training: their heart is more efficient and pumps
            more blood with each beat.
          </p>
          <p>
            From one day to the next it moves by a few beats. Those changes, compared with your own average, are what tell
            you about your recovery.
          </p>
        </>
      ),
    },
    {
      id: "how-to-measure",
      title: "How to measure it",
      content: (
        <>
          <ul>
            <li>
              <strong>By hand</strong>: in the morning when you wake up, still lying down, before coffee. Count your pulse
              at the wrist or neck for 30 seconds and double it.
            </li>
            <li>
              <strong>With a watch</strong>: Apple Watch estimates it every day from the readings taken while you are still,
              and writes it to the Health app. Other watches do the same.
            </li>
          </ul>
          <p>Whatever the method, stick with it: numbers from two different methods don&apos;t compare.</p>
        </>
      ),
    },
    {
      id: "what-raises-it",
      title: "What pushes it up",
      content: (
        <ul>
          <li>
            <strong>Training fatigue</strong>, when hard sessions stack up without enough rest.
          </li>
          <li>
            <strong>A short or restless night</strong>.
          </li>
          <li>
            <strong>Alcohol</strong>: it speeds up the heart during the night, and it shows the next morning.
          </li>
          <li>
            <strong>An infection coming on</strong>, even before a fever or the first symptoms.
          </li>
          <li>
            <strong>Heat, dehydration, stress, a late meal or caffeine late in the day</strong>.
          </li>
        </ul>
      ),
    },
    {
      id: "when-to-back-off",
      title: "How big a rise means backing off",
      content: (
        <>
          <p>A simple rule of thumb, to adapt to yourself:</p>
          <ul>
            <li>
              <strong>1 to 3 beats above your average</strong> on a single morning: noise, nothing to change.
            </li>
            <li>
              <strong>5 beats or more</strong>, two mornings in a row or more: go lighter, sleep more, look at what changed
              in your evenings.
            </li>
            <li>
              <strong>A clear rise with signs of illness</strong> (sore throat, fever, aches without a workout): no hard
              sessions until it comes back down.
            </li>
          </ul>
          <p>
            A resting heart rate that stays above 100, or a very low one with dizziness, shortness of breath or chest pain,
            calls for medical advice.
          </p>
        </>
      ),
    },
    {
      id: "with-hrv",
      title: "Read it together with HRV",
      content: (
        <p>
          Resting heart rate and <Link href="/en/guides/apple-watch-hrv">heart rate variability (HRV)</Link> both reflect
          the state of your nervous system. A resting heart rate going up while HRV goes down is a strong sign of fatigue.
          One without the other is often passing. Add your night, and you have the three signals most recovery tools follow
          (see also <Link href="/en/guides/rest-days-between-workouts">the signs you need more rest</Link>).
        </p>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: 25% of the score",
    text: "Pulse reads the resting heart rate your watch writes to Apple Health and compares it with your baseline. At your normal or below, this factor is at its maximum; every beat above takes points off, and at 7 beats above it is already under half. It makes up 25% of the recovery score, with sleep (25%) and HRV (50%).",
  },
  faq: [
    {
      question: "What is a normal resting heart rate?",
      answer:
        "For adults, the usual range is 60 to 100 beats per minute, and often lower in endurance athletes. To follow your recovery, your own average matters more than these ranges.",
    },
    {
      question: "Why is my resting heart rate higher after drinking?",
      answer:
        "Alcohol speeds up the heart during the night and slows the recovery of the nervous system. Even moderate drinking can show the next morning, on resting heart rate as well as HRV.",
    },
    {
      question: "My resting heart rate has been falling for weeks: is that normal?",
      answer:
        "If you do regular endurance training, yes: it's a sign your heart is adapting. If it drops sharply for no reason, or comes with dizziness or shortness of breath, talk to a doctor.",
    },
  ],
  sources: [
    study(
      "Buchheit, Frontiers in Physiology, 2014.",
      "Monitoring training status with HR measures: do all roads lead to Rome?",
    ),
    study(
      "Pietilä et al., JMIR Mental Health, 2018.",
      "Acute Effect of Alcohol Intake on Cardiovascular Autonomic Regulation During the First Hours of Sleep in a Large Real-World Sample of Finnish Employees: Observational Study",
    ),
  ],
  related: ["hrv", "sleep", "restDays"],
};
