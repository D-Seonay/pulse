import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const recoveryScoreEn: Guide = {
  key: "recoveryScore",
  locale: "en",
  slug: "recovery-score-apple-watch",
  title: "Recovery score: how it works, and how to get one on Apple Watch without a subscription",
  metaTitle: "Apple Watch recovery score, no subscription",
  description:
    "A recovery score combines sleep, HRV and resting heart rate against your own normal. How it is built, how to read it, and how to get one with no subscription.",
  answer:
    "A recovery score sums up your night, your heart rate variability (HRV) and your resting heart rate every morning, compared with your own normal. It helps you choose how hard to train, it doesn't diagnose anything. If your watch writes these readings to Apple Health, an app can work it out with no extra strap and no subscription.",
  ogTitle: ["Your morning score,", "no subscription."],
  published: "2026-12-12",
  updated: "2026-12-28",
  minutes: 6,
  sections: [
    {
      id: "what-it-is",
      title: "What a recovery score is",
      content: (
        <>
          <p>
            It is a number you read in the morning, often out of 100, that tells you how well your body has bounced back
            from the previous days. It doesn&apos;t measure your muscles directly: it reads signals taken overnight that
            reflect your overall fatigue.
          </p>
          <p>
            Its point is practical: deciding whether to do the planned workout, make it lighter or take a rest day. Without
            a score, you rely on how you feel, which is useful but easy to fool (a coffee, a good mood, and the fatigue goes
            unnoticed).
          </p>
        </>
      ),
    },
    {
      id: "how-it-is-built",
      title: "How these scores are built",
      content: (
        <>
          <p>Most recovery scores rest on the same three signals:</p>
          <ul>
            <li>
              <strong>Sleep</strong>: how long you slept, sometimes your share of deep sleep, sometimes the shortfall built
              up over several nights (see <Link href="/en/guides/sleep-and-muscle-growth">sleep and muscle growth</Link>).
            </li>
            <li>
              <strong>HRV</strong>: it rises when your body recovers and falls with fatigue, stress or alcohol (see{" "}
              <Link href="/en/guides/apple-watch-hrv">how to read Apple Watch HRV</Link>).
            </li>
            <li>
              <strong>Resting heart rate</strong>: a few beats above your usual often signal fatigue or an illness coming on
              (see <Link href="/en/guides/resting-heart-rate-recovery">resting heart rate</Link>).
            </li>
          </ul>
          <p>
            The key is the <strong>baseline</strong>: each reading is compared with your own normal over the previous one or
            two weeks, not with a population average. Each signal becomes a sub-score, then the sub-scores are weighted and
            added up. Some products add other readings (breathing rate, skin temperature, the previous day&apos;s effort).
          </p>
          <p>
            Because the signals, methods and weights differ from one product to another, a 70 on one isn&apos;t a 70 on
            another. Compare your score with itself, day after day.
          </p>
        </>
      ),
    },
    {
      id: "how-to-read-it",
      title: "How to read it",
      content: (
        <>
          <ul>
            <li>
              <strong>Look at the trend, not a single morning</strong>: research on athletes suggests following HRV over
              several days (a 7-day average) rather than a single reading.
            </li>
            <li>
              <strong>Look at what pulled it down</strong>: a short night after a late evening doesn&apos;t mean the same as
              a low HRV with a resting heart rate that has been climbing for three days.
            </li>
            <li>
              <strong>Give it time to learn</strong>: in the first two weeks, your baseline is still being built and the
              score is less reliable.
            </li>
            <li>
              <strong>Keep listening to your body</strong>: a high score doesn&apos;t mean you must push if you feel unwell,
              and one low morning is no reason to cancel.
            </li>
          </ul>
          <p>
            Studies have compared a fixed plan with training guided by HRV each morning: a hard session when it is within
            normal, an easy one when it drops. The guided groups improved as much or more, with fewer hard sessions. A
            recovery score is still a training guide: symptoms that last, an unusually high resting heart rate or feeling
            faint call for medical advice.
          </p>
        </>
      ),
    },
    {
      id: "products",
      title: "Whoop, Oura, Garmin, Apple Watch: who gives what",
      content: (
        <>
          <ul>
            <li>
              <strong>Whoop</strong> works with its own strap, which has no screen, and a paid membership. Its recovery score
              draws on HRV, resting heart rate and sleep, among other things.
            </li>
            <li>
              <strong>Oura</strong> is a ring, with a morning score (Readiness); its full set of features needs a
              membership.
            </li>
            <li>
              <strong>Garmin</strong> offers markers such as Body Battery and Training Readiness on some of its watches.
            </li>
            <li>
              <strong>Apple Watch</strong> records HRV, resting heart rate and sleep in the iPhone&apos;s Health app. Since
              watchOS 27, Apple Watch Series 12 and Apple Watch Ultra 4 have a daily score, Readiness, out of 10, based on
              recent activity, vitals and sleep score; Apple doesn&apos;t publish how it is calculated. On other models, the
              Health app shows these readings one by one: to bring them together into a morning score compared with your
              normal, you need an app that reads them.
            </li>
          </ul>
          <p>
            For sleep, validation studies compare watches, rings and straps with readings from a sleep lab: these devices
            estimate total sleep time well, and the split into sleep stages less well. A score that leans mostly on duration
            and on your own normal copes better with those gaps.
          </p>
        </>
      ),
    },
    {
      id: "apple-watch",
      title: "Getting a score with an Apple Watch, no subscription",
      content: (
        <>
          <p>
            If you already have an Apple Watch, or another watch that writes sleep, HRV and resting heart rate to Apple
            Health, you have the readings. Three things are left:
          </p>
          <ul>
            <li>
              <strong>Wear the watch at night</strong>, with sleep tracking turned on, so that HRV and sleep get recorded.
            </li>
            <li>
              <strong>An app that reads Apple Health</strong> with your permission, builds your baseline and works out the
              score every morning.
            </li>
            <li>
              <strong>Two weeks of patience</strong>, while your normal takes shape.
            </li>
          </ul>
          <p>In Pulse, the score puts your day into one of four states, and each state changes the planned workout:</p>
          <ul>
            <li>
              <strong>Optimal (90 and above)</strong>: the planned workout, as it is.
            </li>
            <li>
              <strong>Normal (65 to 89)</strong>: the planned workout, with 15 seconds more rest between sets.
            </li>
            <li>
              <strong>Moderate fatigue (40 to 64)</strong>: about 20% fewer sets, effort capped at RPE 7.5 and 45 seconds
              more rest. An interval run gets lighter or becomes an easy run, a long run gets shorter.
            </li>
            <li>
              <strong>Overreached (below 40)</strong>: 20 minutes of mobility or rest, your choice; for a run, rest is
              suggested.
            </li>
          </ul>
          <p>
            Weights only go up on Optimal or Normal days (see also{" "}
            <Link href="/en/guides/rest-days-between-workouts">how many rest days you need</Link>).
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: a score every morning, free and with no account",
    text: "Pulse reads your watch's HRV (SDNN), resting heart rate and sleep from Apple Health. HRV makes up 50% of the score, compared with the median of your previous 14 days (one unusual night doesn't shift your normal); resting heart rate 25%, compared with your average over the previous 7 days; sleep 25%, with last night measured against your goal and the shortfall over the last 7 nights. The HRV factor kicks in after 5 nights, and the baseline is complete after 14. Without a watch, a three-question check-in (sleep, soreness and pain, motivation) gives an estimated score. Pulse is free, with no account or subscription, and the values read from Apple Health stay on your iPhone (iOS 26 or later).",
  },
  faq: [
    {
      question: "Can you get a recovery score without a subscription?",
      answer:
        "Yes, if your watch already writes sleep, HRV and resting heart rate to Apple Health: an app can read these readings and work out the score on your iPhone. Pulse does it for free, with no account or subscription.",
    },
    {
      question: "Does Apple Watch give a recovery score?",
      answer:
        "On Apple Watch Series 12 and Apple Watch Ultra 4, yes: since watchOS 27, the Readiness app gives a daily score out of 10. Other models record HRV, resting heart rate and sleep in the Health app, where you see them one by one: to bring them together into a morning score compared with your normal, you need an app that reads them, such as Pulse.",
    },
    {
      question: "Can you compare scores from two devices?",
      answer:
        "No. Each product picks its own signals, its own way of measuring HRV and its own weights: the same morning can give two different numbers. Compare each score with itself, over several days.",
    },
    {
      question: "My score is low but I feel fine: should I train?",
      answer:
        "One low morning is often a blip: check which signal pulled it down and do a slightly lighter session rather than skipping it. If the score stays low for several days, take a rest day.",
    },
  ],
  sources: [
    study(
      "Kiviniemi et al., European Journal of Applied Physiology, 2007.",
      "Endurance training guided individually by daily heart rate variability measurements",
    ),
    study(
      "Plews et al., Sports Medicine, 2013.",
      "Training adaptation and heart rate variability in elite endurance athletes: opening the door to effective monitoring",
    ),
    study(
      "Javaloyes et al., International Journal of Sports Physiology and Performance, 2019.",
      "Training Prescription Guided by Heart-Rate Variability in Cycling",
    ),
    study(
      "Miller et al., Sensors, 2022.",
      "A Validation of Six Wearable Devices for Estimating Sleep, Heart Rate and Heart Rate Variability in Healthy Adults",
    ),
  ],
  related: ["hrv", "restingHeartRate", "sleep"],
};
