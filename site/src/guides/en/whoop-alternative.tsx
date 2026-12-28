import Link from "next/link";
import { GuideTable } from "@/components/guides/GuideTable";
import { study } from "../sources";
import type { Guide } from "../types";

export const whoopAlternativeEn: Guide = {
  key: "whoopAlternative",
  locale: "en",
  slug: "whoop-alternative",
  title: "A Whoop alternative with no subscription, using the watch you already wear",
  metaTitle: "Free Whoop alternative for Apple Watch",
  description:
    "Whoop needs its own strap and a membership. If your watch already puts sleep, HRV and resting heart rate in Apple Health, a free app gives a similar score.",
  answer:
    "Whoop's recovery score rests mostly on HRV, resting heart rate and sleep, measured by its strap and read through a membership. If you already wear an Apple Watch to bed, those readings are in Apple Health: an app like Pulse can compare them with your normal and give you a score every morning, for free. You lose the strap you never take off; you keep most of the score.",
  ogTitle: ["Whoop's morning score,", "no subscription."],
  published: "2026-12-28",
  updated: "2026-12-28",
  minutes: 5,
  sections: [
    {
      id: "whoop",
      title: "What Whoop does",
      content: (
        <>
          <p>
            Whoop is a screenless strap, worn day and night, that charges on your wrist. It isn&apos;t sold on its own: the
            strap comes with a yearly membership, in several tiers. The app runs on iPhone and Android, with a Whoop account.
          </p>
          <p>
            Every morning, Whoop gives a recovery score as a percentage. It rests on heart rate variability (HRV), resting
            heart rate, respiratory rate and sleep, compared with your own usual values. Whoop adds a day effort score (Strain)
            and sleep advice.
          </p>
          <p>
            Its strength is continuous wear: you forget the strap, it never leaves your wrist. For sleep, a study compared it
            with a sleep lab: it estimates total sleep time well and sleep stages less well, like other watches and rings.
          </p>
        </>
      ),
    },
    {
      id: "apple-watch",
      title: "What your Apple Watch already measures",
      content: (
        <>
          <p>
            Worn to bed with sleep tracking on, Apple Watch writes to Apple Health the three readings behind most of a recovery
            score:
          </p>
          <ul>
            <li>
              <strong>sleep</strong>, with its stages (see{" "}
              <Link href="/en/guides/sleep-and-muscle-growth">sleep and muscle growth</Link>);
            </li>
            <li>
              <strong>HRV</strong>, as SDNN, where Whoop reports RMSSD: both follow the same trend, but their numbers
              don&apos;t compare (see <Link href="/en/guides/apple-watch-hrv">how to read Apple Watch HRV</Link>);
            </li>
            <li>
              <strong>resting heart rate</strong> (see{" "}
              <Link href="/en/guides/resting-heart-rate-recovery">resting heart rate</Link>).
            </li>
          </ul>
          <p>
            Since watchOS 27, Apple has a daily score of its own, Readiness, out of 10, but only on Apple Watch Series 12 and
            Apple Watch Ultra 4. On other models the readings are there, one by one, in the Health app: what is missing is an
            app that turns them into a score against your normal (see{" "}
            <Link href="/en/guides/recovery-score-apple-watch">how a recovery score works</Link>).
          </p>
        </>
      ),
    },
    {
      id: "comparison",
      title: "Whoop or Apple Watch with Pulse: the comparison",
      content: (
        <>
          <GuideTable caption="Whoop or Apple Watch with Pulse">
            <thead>
              <tr>
                <th scope="col">Criterion</th>
                <th scope="col">Whoop</th>
                <th scope="col">Apple Watch with Pulse</th>
              </tr>
            </thead>
            <tbody>
              <tr>
                <th scope="row">Hardware</th>
                <td>Screenless strap, included in the membership</td>
                <td>The watch you already own (or another one that writes to Apple Health)</td>
              </tr>
              <tr>
                <th scope="row">Price</th>
                <td>Yearly membership</td>
                <td>Free, no in-app purchase</td>
              </tr>
              <tr>
                <th scope="row">Readings in the score</th>
                <td>HRV (RMSSD), resting heart rate, respiratory rate, sleep</td>
                <td>HRV (SDNN), resting heart rate, sleep</td>
              </tr>
              <tr>
                <th scope="row">What the score changes</th>
                <td>An effort guideline for the day</td>
                <td>The day&apos;s strength workout or run, adjusted automatically</td>
              </tr>
              <tr>
                <th scope="row">Phone</th>
                <td>iPhone and Android</td>
                <td>iPhone only (iOS 26 or later)</td>
              </tr>
              <tr>
                <th scope="row">Account and data</th>
                <td>Whoop account, data synced by Whoop</td>
                <td>No account; values read from Apple Health stay on the iPhone</td>
              </tr>
            </tbody>
          </GuideTable>
          <p>
            The two scores don&apos;t compare number for number: each product picks its own readings and weights. What
            matters is following one score over several days, and acting on it: studies compared a fixed plan with training
            set each morning by HRV, and the guided groups improved as much or more, with fewer hard workouts.
          </p>
        </>
      ),
    },
    {
      id: "trade-offs",
      title: "What you give up without Whoop",
      content: (
        <>
          <ul>
            <li>
              <strong>Charging</strong>: Apple Watch needs charging often, at a time when you are not asleep. A night without
              the watch is a night without readings.
            </li>
            <li>
              <strong>Respiratory rate</strong> isn&apos;t part of the Pulse score: it sticks to HRV, resting heart rate and
              sleep.
            </li>
            <li>
              <strong>Android</strong>: Pulse is on iPhone only.
            </li>
            <li>
              <strong>Comfort at night</strong>: some people sleep better with a thin strap than with a watch.
            </li>
          </ul>
          <p>
            If you don&apos;t own a watch yet and mostly want a score you never think about, Whoop is still a sound choice.
            If you already wear an Apple Watch, another membership adds little to the score itself. Whoop is a trademark of
            WHOOP, Inc.; Pulse is not affiliated with it.
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: the morning score, no extra strap",
    text: "Pulse reads your watch's HRV (SDNN), resting heart rate and sleep from Apple Health. HRV counts for 50% of the score, compared with the median of your previous 14 days; resting heart rate for 25%, compared with your average over the previous 7 days; sleep for 25%. The score puts your day in one of four states, and the day's strength workout or run adjusts: weights only go up on days you are in shape, fewer sets and longer rest when fatigue builds. Without a watch, a three-question check-in gives an estimated score. Free, no account, no subscription, on iPhone (iOS 26 or later).",
  },
  faq: [
    {
      question: "Is there a free alternative to Whoop?",
      answer:
        "If you already have an Apple Watch, yes: it measures sleep, HRV and resting heart rate, and an app like Pulse turns them into a recovery score every morning, for free, with no account and no subscription.",
    },
    {
      question: "Can you get Whoop's recovery score on Apple Watch?",
      answer:
        "Not Whoop's own score, which belongs to its strap. But Apple Watch measures the same main signals, and an app can turn them into a similar score, compared with your own normal.",
    },
    {
      question: "Is the Pulse score as good as Whoop's?",
      answer:
        "They don't compare number for number: Whoop adds respiratory rate and measures HRV differently (RMSSD versus SDNN on Apple Watch). Both aim at the same thing, spotting your fatigue: compare each score with itself, over several days.",
    },
    {
      question: "Do I need to wear my Apple Watch to bed?",
      answer:
        "Yes: HRV and sleep are measured overnight. Charge the watch at another time of day, for example in the morning or while you shower.",
    },
  ],
  sources: [
    study(
      "Miller et al., Journal of Sports Sciences, 2020.",
      "A validation study of the WHOOP strap against polysomnography to assess sleep",
    ),
    study(
      "Miller et al., Sensors, 2022.",
      "A Validation of Six Wearable Devices for Estimating Sleep, Heart Rate and Heart Rate Variability in Healthy Adults",
    ),
    study(
      "Kiviniemi et al., European Journal of Applied Physiology, 2007.",
      "Endurance training guided individually by daily heart rate variability measurements",
    ),
  ],
  related: ["recoveryScore", "hrv", "sleep"],
};
