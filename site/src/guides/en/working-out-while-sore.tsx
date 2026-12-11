import Link from "next/link";
import { study } from "../sources";
import type { Guide } from "../types";

export const sorenessEn: Guide = {
  key: "soreness",
  locale: "en",
  slug: "working-out-while-sore",
  title: "Working out while sore: good idea or not?",
  metaTitle: "Should you work out while sore?",
  description:
    "Muscle soreness peaks 24 to 72 hours after a workout. When you can train anyway, when it's better to wait, and what soreness doesn't tell you.",
  answer:
    "With mild soreness, you can train: work other muscles, or the same ones lighter. With severe soreness that gets in the way of moving, leave that muscle alone for a day or two. And a workout that leaves you not sore is not a wasted workout.",
  ogTitle: ["Lifting while", "you're sore?"],
  published: "2026-12-11",
  updated: "2026-12-11",
  minutes: 5,
  sections: [
    {
      id: "where-it-comes-from",
      title: "Where soreness comes from",
      content: (
        <>
          <p>
            Delayed onset muscle soreness (DOMS) comes from tiny damage to muscle fibers and the inflammation that follows.
            It mostly shows up after a new exercise, a comeback, or movements where the muscle brakes under load: the way
            down in a squat, the lowering of a curl, downhill running.
          </p>
          <p>
            It isn&apos;t lactic acid: the lactate produced during exercise is cleared within about an hour. Soreness, on
            the other hand, arrives a few hours after the workout, peaks <strong>between 24 and 72 hours</strong> and
            usually fades within 5 to 7 days.
          </p>
        </>
      ),
    },
    {
      id: "not-progress",
      title: "Soreness doesn't mean progress",
      content: (
        <>
          <p>
            After a few sessions of the same exercise, soreness drops sharply: the muscle has protected itself. This is the
            repeated bout effect, well described in research. It doesn&apos;t mean the workout works any less.
          </p>
          <p>
            Soreness is not a good measure of muscle growth. To judge a session, look at your weights and reps from one
            week to the next instead: that&apos;s the idea behind{" "}
            <Link href="/en/guides/progressive-overload">progressive overload</Link>.
          </p>
        </>
      ),
    },
    {
      id: "when-to-train",
      title: "When you can train anyway",
      content: (
        <>
          <div className="guide-table">
            <table>
              <caption>Soreness and today&apos;s workout</caption>
              <thead>
                <tr>
                  <th scope="col">Soreness</th>
                  <th scope="col">How it feels</th>
                  <th scope="col">What you can do</th>
                </tr>
              </thead>
              <tbody>
                <tr>
                  <th scope="row">Mild</th>
                  <td>Tender to the touch, gone after the warm-up</td>
                  <td>The planned workout</td>
                </tr>
                <tr>
                  <th scope="row">Marked</th>
                  <td>It limits your range of motion, you feel weaker</td>
                  <td>Other muscles, or the same ones lighter</td>
                </tr>
                <tr>
                  <th scope="row">Severe</th>
                  <td>It gets in the way of walking, stairs, sleep</td>
                  <td>Active rest: walking, easy cycling, mobility</td>
                </tr>
              </tbody>
            </table>
          </div>
          <p>
            While you&apos;re sore, the affected muscle is often weaker for a few days. Forcing a heavy weight on a very sore
            muscle mostly means risking sloppier form.
          </p>
        </>
      ),
    },
    {
      id: "what-helps",
      title: "What helps, and what doesn't",
      content: (
        <>
          <ul>
            <li>
              <strong>Moving gently</strong> eases it for a while: a warm-up, a walk, a bit of cycling.
            </li>
            <li>
              <strong>Massage</strong> is among the methods that reduce soreness best in studies.
            </li>
            <li>
              <strong>Sleeping well</strong> remains the basis of recovery (see{" "}
              <Link href="/en/guides/sleep-and-muscle-growth">sleep and muscle growth</Link>).
            </li>
            <li>
              <strong>Build up in steps</strong>: start a new exercise light to limit soreness in the first sessions.
            </li>
          </ul>
          <p>
            Stretching, on the other hand, doesn&apos;t prevent soreness: a Cochrane review finds only a negligible effect.
            And don&apos;t take medication just so you can train through the pain.
          </p>
        </>
      ),
    },
    {
      id: "warning-signs",
      title: "When it's no longer soreness",
      content: (
        <>
          <p>These signs are not soreness and call for medical advice:</p>
          <ul>
            <li>a sharp, specific pain that started during the effort;</li>
            <li>pain in a joint rather than in the muscle;</li>
            <li>pain that doesn&apos;t ease after a week;</li>
            <li>
              a very swollen muscle, unusual weakness or dark urine after a very hard session:{" "}
              <strong>see a doctor quickly</strong>.
            </li>
          </ul>
        </>
      ),
    },
  ],
  pulse: {
    title: "In Pulse: your soreness counts",
    text: "The morning check-in asks about your soreness and pain. Answering “Sharp pain” blocks any weight increase that day; without a watch, “Severe” blocks it too. The evening journal has a Soreness tag: after a few evenings, Pulse shows you how it changes the next day.",
  },
  faq: [
    {
      question: "Is muscle soreness caused by lactic acid?",
      answer:
        "No. The lactate produced during exercise is cleared within about an hour. Soreness comes from tiny damage to muscle fibers and the inflammation that follows, mostly after new movements or ones where the muscle brakes under load.",
    },
    {
      question: "Why don't I get sore after my workouts any more?",
      answer:
        "Because your body has got used to the exercise: it's the repeated bout effect. It doesn't mean the workout is less effective. To judge it, look at your weights and reps, not your soreness.",
    },
    {
      question: "How long does muscle soreness last?",
      answer:
        "It shows up a few hours after the workout, peaks between 24 and 72 hours, and usually fades within 5 to 7 days.",
    },
  ],
  sources: [
    study(
      "Cheung, Hume and Maxwell, Sports Medicine, 2003.",
      "Delayed onset muscle soreness: treatment strategies and performance factors",
    ),
    study(
      "McHugh, Scandinavian Journal of Medicine & Science in Sports, 2003.",
      "Recent advances in the understanding of the repeated bout effect: the protective effect against muscle damage from a single bout of eccentric exercise",
    ),
    study(
      "Herbert, de Noronha and Kamper, Cochrane Database of Systematic Reviews, 2011.",
      "Stretching to prevent or reduce muscle soreness after exercise",
    ),
    study(
      "Dupuy et al., Frontiers in Physiology, 2018.",
      "An Evidence-Based Approach for Choosing Post-exercise Recovery Techniques to Reduce Markers of Muscle Damage, Soreness, Fatigue, and Inflammation: A Systematic Review With Meta-Analysis",
    ),
  ],
  related: ["restDays", "progressiveOverload", "sleep"],
};
