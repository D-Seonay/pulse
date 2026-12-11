import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const hrvEn: Guide = {
  key: "hrv",
  locale: "en",
  slug: "apple-watch-hrv",
  title: "Apple Watch HRV: how to read it to know if you've recovered",
  metaTitle: "Apple Watch HRV: what it says about recovery",
  description:
    "HRV measures the tiny changes between heartbeats. What your Apple Watch number really is, why you should compare it to your own normal, and what to do with it.",
  answer:
    "HRV (heart rate variability) measures how much the time between two heartbeats varies. The higher it is compared with your own normal, the better you have usually recovered. Don't compare it with anyone else's: only your trend over several days counts.",
  ogTitle: ["Your HRV, and what", "it says about you."],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 7,
  sections: [
    {
      id: "what-it-measures",
      title: "What HRV measures",
      content: (
        <>
          <p>
            Your heart doesn&apos;t beat like a metronome. At 60 beats per minute, the gap between two beats isn&apos;t
            always exactly one second: it varies by a few dozen milliseconds. That variation is what HRV measures.
          </p>
          <p>
            It reflects the balance of your autonomic nervous system. When your body is at rest and recovering, the
            parasympathetic &quot;brake&quot; dominates and variability goes up. When it is under strain (fatigue, an illness
            coming on, stress, alcohol, a short night), it goes down.
          </p>
        </>
      ),
    },
    {
      id: "sdnn",
      title: "The Apple Watch number: SDNN",
      content: (
        <>
          <p>
            Apple Watch measures HRV in the background at different times of the day and night, and saves it in the Health
            app in milliseconds. It uses a calculation method called <strong>SDNN</strong>.
          </p>
          <p>
            Many other devices (rings, straps, chest belts) report <strong>RMSSD</strong>, often measured during deep
            sleep. Both follow the same trends, but the numbers don&apos;t compare: 45 ms on an Apple Watch and 45 ms on
            another device don&apos;t mean the same thing.
          </p>
          <p>
            HRV also moves with the time of the reading, your position and movement. Readings taken at night or on waking,
            at rest, are the most comparable from one day to the next.
          </p>
        </>
      ),
    },
    {
      id: "your-normal",
      title: "Why compare it to your own normal",
      content: (
        <>
          <p>
            HRV varies enormously from one person to another, with age, genetics and fitness, and it falls over the years.
            30 ms can be normal for one person and low for another. So there is no universal &quot;good&quot; HRV.
          </p>
          <p>What counts:</p>
          <ul>
            <li>
              <strong>your baseline</strong>, built over one to two weeks;
            </li>
            <li>
              <strong>the trend</strong>: research on athletes suggests following a 7-day average rather than a single
              reading;
            </li>
            <li>
              <strong>the other signals</strong>: a low HRV with a{" "}
              <Link href="/en/guides/resting-heart-rate-recovery">resting heart rate</Link> higher than usual is a much more
              reliable signal than a low HRV alone.
            </li>
          </ul>
        </>
      ),
    },
    {
      id: "what-lowers-it",
      title: "What lowers your HRV",
      content: (
        <ul>
          <li>
            <strong>Alcohol</strong>: even moderate drinking lowers it during the first hours of sleep, and it shows the
            next morning.
          </li>
          <li>
            <strong>A short or restless night</strong> (see{" "}
            <Link href="/en/guides/sleep-and-muscle-growth">sleep and muscle growth</Link>).
          </li>
          <li>
            <strong>A very hard session</strong>, especially late in the evening.
          </li>
          <li>
            <strong>An illness coming on</strong>: HRV sometimes drops before the first symptoms.
          </li>
          <li>
            <strong>Stress, heat, dehydration, a big late meal</strong>.
          </li>
        </ul>
      ),
    },
    {
      id: "training",
      title: "What to do with it for training",
      content: (
        <>
          <p>
            Studies have compared a fixed plan with training guided by morning HRV: a hard session when HRV is normal or
            above, an easy one when it drops. The HRV-guided group improved as much or more, with fewer hard sessions. In
            practice:
          </p>
          <ul>
            <li>
              <strong>HRV within your normal or above</strong>: the planned workout.
            </li>
            <li>
              <strong>HRV clearly below your normal</strong>: go lighter (fewer sets, slightly lower weights).
            </li>
            <li>
              <strong>Several low days, with a high resting heart rate</strong>: a rest or mobility day.
            </li>
          </ul>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: HRV is half of the score",
    text: "Pulse reads the HRV (SDNN) your watch writes to Apple Health and compares it with your own baseline, on a logarithmic scale that smooths out swings. It makes up 50% of the recovery score, next to sleep and resting heart rate (25% each). The HRV factor kicks in after 5 nights, and the baseline is complete after 14 nights. Any watch that writes HRV to Apple Health works.",
  },
  faq: [
    {
      question: "What is a good HRV?",
      answer:
        "There is no universal good number: HRV varies a lot from one person to another and falls with age. A good HRV is one within your normal or above it. Compare yourself with yourself over two weeks.",
    },
    {
      question: "Why is my Apple Watch HRV different from my ring or strap?",
      answer:
        "Because they don't calculate the same thing: Apple Watch reports SDNN, many other devices RMSSD, often measured during deep sleep. The trends look alike, but the numbers don't compare.",
    },
    {
      question: "My HRV dropped this morning: should I skip my workout?",
      answer:
        "Not for a single reading. Check whether your resting heart rate is also higher and whether you slept badly. If everything points to fatigue, make the session lighter rather than skipping it. If it lasts several days, take a rest day.",
    },
  ],
  sources: [
    study(
      "Task Force of the European Society of Cardiology and the North American Society of Pacing and Electrophysiology, Circulation, 1996.",
      "Heart rate variability: standards of measurement, physiological interpretation and clinical use",
    ),
    study(
      "Plews et al., Sports Medicine, 2013.",
      "Training adaptation and heart rate variability in elite endurance athletes: opening the door to effective monitoring",
    ),
    study(
      "Kiviniemi et al., European Journal of Applied Physiology, 2007.",
      "Endurance training guided individually by daily heart rate variability measurements",
    ),
    study(
      "Pietilä et al., JMIR Mental Health, 2018.",
      "Acute Effect of Alcohol Intake on Cardiovascular Autonomic Regulation During the First Hours of Sleep in a Large Real-World Sample of Finnish Employees: Observational Study",
    ),
  ],
  related: ["restingHeartRate", "sleep", "restDays"],
};
