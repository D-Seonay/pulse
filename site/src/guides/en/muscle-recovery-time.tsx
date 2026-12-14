import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const recoveryTimeEn: Guide = {
  key: "recoveryTime",
  locale: "en",
  slug: "muscle-recovery-time",
  title: "Muscle recovery time: how long do muscles take to recover after lifting?",
  metaTitle: "Muscle recovery time: how long does it take?",
  description:
    "Usually 48 to 72 hours for a muscle to recover from a hard session. What makes that time shorter or longer, and how to tell if a muscle is ready to train again.",
  answer:
    "Allow 48 to 72 hours, as a rule, for a muscle to recover from a hard session. A light session takes about a day, while a big session or a new exercise can take 4 to 5 days. In the meantime, you can train other muscles.",
  ogTitle: ["How long", "to recover?"],
  published: "2026-12-12",
  updated: "2026-12-12",
  minutes: 6,
  sections: [
    {
      id: "what-recovers",
      title: "What recovers after a workout",
      content: (
        <>
          <p>After a strength workout, three things recover, each at its own pace:</p>
          <ul>
            <li>
              <strong>the muscle&apos;s energy stores</strong>: they refill within a few hours to a day, if you eat enough;
            </li>
            <li>
              <strong>building</strong>: muscle protein synthesis more than doubles 24 hours after a heavy session, then is
              almost back to normal by about 36 hours;
            </li>
            <li>
              <strong>strength and the small tears in the fibres</strong>: the slowest part, often 2 to 3 days, sometimes
              more after a very hard session.
            </li>
          </ul>
          <p>
            So a muscle doesn&apos;t have a single recovery time. To know when to train it again, strength is what matters
            most: until it&apos;s back, another hard session gives you less and is done with sloppier form.
          </p>
        </>
      ),
    },
    {
      id: "how-long",
      title: "How long, depending on your session",
      content: (
        <>
          <p>
            The usual rule of thumb is 48 hours between two hard sessions for the same muscle (see{" "}
            <Link href="/en/guides/rest-days-between-workouts">how many rest days</Link>). But the time mostly changes with
            the volume of the session and how new the effort is:
          </p>
          <div className="guide-table">
            <table>
              <caption>Rough recovery time for a muscle</caption>
              <thead>
                <tr>
                  <th scope="col">Session</th>
                  <th scope="col">Example</th>
                  <th scope="col">Recovery</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Light</th>
                  <td>3 or 4 sets, far from failure</td>
                  <td>About 24 hours</td>
                </tr>
                <tr>
                  <th scope="row">Standard</th>
                  <td>6 to 10 hard sets for the muscle</td>
                  <td>About 48 hours</td>
                </tr>
                <tr>
                  <th scope="row">High volume</th>
                  <td>More than 10 sets, many taken to failure</td>
                  <td>72 hours or more</td>
                </tr>
                <tr>
                  <th scope="row">New</th>
                  <td>An exercise you&apos;ve never done, a comeback, very slow lowering phases</td>
                  <td>3 to 5 days</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            These are ballpark figures, not rules. A study of trained men shows it well: after 8 sets of 10 reps for the
            legs, their strength still hadn&apos;t come back 72 hours later. After 8 sets of 3 heavier reps, it had.
            It&apos;s volume, more than load, that makes recovery longer.
          </p>
        </>
      ),
    },
    {
      id: "factors",
      title: "What speeds up or slows down recovery",
      content: (
        <>
          <ul>
            <li>
              Your training level: a muscle used to an exercise recovers faster. In the first weeks, and after a change of
              routine, plan more rest and expect some{" "}
              <Link href="/en/guides/working-out-while-sore">soreness</Link>.
            </li>
            <li>
              Your sleep: much of the repair happens at night. A week of short nights slows everything down (see{" "}
              <Link href="/en/guides/sleep-and-muscle-growth">sleep and muscle growth</Link>).
            </li>
            <li>
              What you eat: enough protein, around 1.6 g per kilogram of body weight per day (about 0.7 g per pound), and
              enough calories. On a strict diet, recovery is slower.
            </li>
            <li>Your age: over the years, you often need a little more time between two hard sessions.</li>
            <li>
              The rest of your life: a physical job, a stressful stretch or a recent illness also weigh on recovery.
            </li>
          </ul>
          <p>
            Ice baths, massage or foam rollers can ease soreness, but they don&apos;t replace sleep or food.
          </p>
        </>
      ),
    },
    {
      id: "how-to-tell",
      title: "How to tell if a muscle has recovered",
      content: (
        <>
          <p>No simple measure tells you where a muscle stands, but a few signs work well:</p>
          <ul>
            <li>your warm-up: if your usual weights go up normally, the muscle is ready;</li>
            <li>
              how it moves: mild stiffness that fades within a few minutes is fine, pain that limits your range of motion
              isn&apos;t;
            </li>
            <li>
              your numbers from one session to the next: if your reps drop on the same exercise, you haven&apos;t recovered
              from the last session yet;
            </li>
            <li>
              how you are in the morning: a resting heart rate higher than usual or an HRV below your normal point to
              overall fatigue, not to one muscle in particular.
            </li>
          </ul>
          <p>
            Pain that doesn&apos;t ease after a week is no longer a matter of recovery: get medical advice. A very swollen
            muscle or dark urine after a very hard session: <strong>see a doctor quickly</strong>.
          </p>
        </>
      ),
    },
    {
      id: "planning",
      title: "Making progress without waiting for full recovery",
      content: (
        <>
          <p>
            Your whole body doesn&apos;t need to have recovered for you to train: while your legs recover, you can work your
            upper body. That&apos;s the whole point of upper / lower or push / pull / legs splits.
          </p>
          <p>
            For a given muscle, a review of 25 studies shows that with the same number of sets, training it once, twice or
            three times a week gives very similar muscle growth. Splitting your sets over two sessions mostly has a practical
            upside: shorter workouts, fresher sets, and less fatigue to recover from after each one. Keep the total within{" "}
            <Link href="/en/guides/sets-per-muscle-per-week">10 to 20 sets a week</Link>.
          </p>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: your recovery decides the load",
    text: "Every morning, Pulse compares your sleep, HRV and resting heart rate with your normal to work out your recovery score. The load only goes up on days when your recovery is Normal or Optimal. On a Moderate fatigue day, the workout gets lighter: about 20% fewer sets, effort capped at RPE 7.5 and longer rests. When you're Overreached, Pulse offers 20 minutes of mobility or rest, your choice.",
  },
  faq: [
    {
      question: "How long does it take for muscles to recover?",
      answer:
        "Usually 48 to 72 hours after a hard session. A light session takes about a day to recover from, while a big session or a new exercise can take 4 to 5 days.",
    },
    {
      question: "Can you train a muscle that hasn't fully recovered?",
      answer:
        "Yes, if all that's left is mild fatigue or slight soreness: make the session lighter. If your usual weights feel too heavy during the warm-up, wait one more day.",
    },
    {
      question: "Do bigger muscles take longer to recover?",
      answer:
        "Often, yes, mostly because you train them with more weight and more sets. After a big leg session, plan on 72 hours rather than 48.",
    },
  ],
  sources: [
    study(
      "MacDougall et al., Canadian Journal of Applied Physiology, 1995.",
      "The time course for elevated muscle protein synthesis following heavy resistance exercise",
    ),
    study(
      "Bartolomei et al., European Journal of Applied Physiology, 2017.",
      "Comparison of the recovery response from high-intensity and high-volume resistance exercise in trained men",
    ),
    study(
      "Schoenfeld, Grgic and Krieger, Journal of Sports Sciences, 2019.",
      "How many times per week should a muscle be trained to maximize muscle hypertrophy? A systematic review and meta-analysis of studies examining the effects of resistance training frequency",
    ),
  ],
  related: ["restDays", "soreness", "sleep"],
};
