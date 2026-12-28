import { describe, expect, it } from "vitest";
import { contactFrames } from "@/components/visual/ContactSheet";
import { CATEGORY_LABEL, CATEGORY_LABEL_EN } from "@/lib/score/engine";
import { adjustSession, SAMPLE_PUSH, SAMPLE_PUSH_EN } from "@/lib/score/session";
import { FAQ, FAQ_EN, faqFor } from "./faq-data";
import { shownInFrench } from "@/lib/screens";
import { FEATURES, FEATURES_EN, featuresFor, featureText, TODAY_SCREEN_ALT_EN } from "./features-data";
import { NUMBERS, numbersFor } from "./numbers-data";

/** Sentences of a body, split after . ! ? or … */
const sentences = (text: string) => text.split(/(?<=[.!?…])\s+/);

describe("FEATURES_EN", () => {
  it("mirrors the French list: same ids, same order, same indexes, same visuals", () => {
    expect(FEATURES_EN.map(({ id, index, screen }) => ({ id, index, screen }))).toEqual(
      FEATURES.map(({ id, index, screen }) => ({ id, index, screen })),
    );
    expect(featuresFor("en")).toBe(FEATURES_EN);
    expect(featuresFor("fr")).toBe(FEATURES);
  });

  it("translates every text, and never uses an em dash as punctuation", () => {
    for (const [index, feature] of FEATURES_EN.entries()) {
      for (const key of ["eyebrow", "title", "lead", "alt"] as const) {
        expect(feature[key].trim(), `${feature.id}.${key}`).not.toBe("");
        expect(feature[key], `${feature.id}.${key}`).not.toBe(FEATURES[index][key]);
        expect(feature[key], `${feature.id}.${key}`).not.toContain("—");
      }
      // As many bullets as in French, each one translated: the same meaning, bullet for bullet.
      expect(feature.points, feature.id).toHaveLength(FEATURES[index].points.length);
      for (const [position, point] of feature.points.entries()) {
        expect(point.trim(), feature.id).not.toBe("");
        expect(point, feature.id).not.toBe(FEATURES[index].points[position]);
        expect(point, feature.id).not.toContain("—");
      }
    }
  });

  it("says a drawing shows the app in French, and a capture too while its English version is missing", () => {
    for (const feature of FEATURES_EN) {
      if (feature.screen === null) expect(feature.alt, feature.id).toMatch(/shown in French/);
      else expect(feature.alt, feature.id).not.toMatch(/French/);
    }
    for (const frame of contactFrames("en", [])) expect(frame.alt, frame.src).toMatch(/shown in French/);
    expect(contactFrames("en", [])[0].alt).toBe(shownInFrench(TODAY_SCREEN_ALT_EN));
  });

  it("shows an English capture as soon as it exists, described without the French caveat", () => {
    const frames = contactFrames("en", ["today", "stats"]);
    expect(frames.map((frame) => frame.src)).toEqual([
      "/screens/en/today.jpg",
      "/screens/workout.jpg",
      "/screens/planning.jpg",
      "/screens/en/stats.jpg",
      "/screens/profile.jpg",
    ]);
    expect(frames[0].alt).toBe(TODAY_SCREEN_ALT_EN);
    expect(frames[1].alt).toMatch(/shown in French/);
    expect(frames[3].alt).not.toMatch(/French/);
    // The French page always keeps its captures.
    expect(contactFrames("fr", ["today"])[0].src).toBe("/screens/today.jpg");
  });

  it("only mentions a dose to say Pulse never recommends one, in the words of the English store sheet", () => {
    for (const feature of FEATURES_EN) {
      for (const sentence of [feature.lead, ...feature.points].flatMap(sentences)) {
        if (/\bdoses?\b/i.test(sentence)) expect(sentence, feature.id).toMatch(/\bnever\b/i);
      }
    }
    expect(featureText(FEATURES_EN.find((feature) => feature.id === "complements")!)).toMatch(/Pulse never recommends a dose\./);
  });

  it("says the evening journal leaves the score alone, and after how many evenings it compares", () => {
    const journal = FEATURES_EN.find((feature) => feature.id === "journal")!;
    expect(featureText(journal)).toMatch(/ten evenings/);
    expect(featureText(journal)).toMatch(/Your score itself doesn't change\./);
  });

  it("carries the news of version 1.0.6 in both languages: pounds and guided intervals", () => {
    const body = (list: typeof FEATURES, id: string) => featureText(list.find((feature) => feature.id === id)!);
    expect(body(FEATURES, "seance")).toMatch(/en kilos ou en livres/);
    expect(body(FEATURES_EN, "seance")).toMatch(/in kilograms or pounds/);
    expect(body(FEATURES, "course")).toMatch(/fractionné guidé/i);
    expect(body(FEATURES_EN, "course")).toMatch(/Guided intervals/);
  });
});

describe("FAQ_EN", () => {
  it("mirrors the French questions: same ids, same order", () => {
    expect(FAQ_EN.map((entry) => entry.id)).toEqual(FAQ.map((entry) => entry.id));
    expect(faqFor("en")).toBe(FAQ_EN);
    expect(faqFor("fr")).toBe(FAQ);
  });

  it("asks questions and answers in short, plain English", () => {
    for (const [index, entry] of FAQ_EN.entries()) {
      expect(entry.question.endsWith("?"), entry.id).toBe(true);
      expect(entry.question, entry.id).not.toBe(FAQ[index].question);
      expect(entry.answer.length, entry.id).toBeGreaterThan(40);
      expect(entry.answer.length, entry.id).toBeLessThan(560);
      expect(`${entry.question} ${entry.answer}`, entry.id).not.toMatch(/[—–]/);
    }
  });

  it("keeps the figures and the caveats of the French answers", () => {
    const answer = (id: string) => FAQ_EN.find((entry) => entry.id === id)!.answer;
    expect(answer("calibration")).toContain("14 nights");
    expect(answer("calibration")).toContain("5 nights");
    expect(answer("medical")).toContain("training guidance, not medical advice");
    expect(answer("course")).toContain("only uses your location during a run you started");
    expect(answer("course")).toContain("only the time is recorded");
    expect(answer("photos")).toMatch(/never leave your iPhone/);
  });

  it("says the app is in both languages, in both languages", () => {
    expect(FAQ.find((entry) => entry.id === "android")!.answer).toContain("en français et en anglais");
    expect(FAQ.find((entry) => entry.id === "android")!.answer).not.toContain("uniquement");
    expect(FAQ_EN.find((entry) => entry.id === "android")!.answer).toContain("in English and French");
  });
});

describe("numbers, categories and the sample session in English", () => {
  it("gives every figure an English label, without changing a value", () => {
    const english = numbersFor("en");
    expect(english.map((figure) => figure.value)).toEqual(NUMBERS.map((figure) => figure.value));
    expect(english.map((figure) => figure.label)).toEqual([
      "ads",
      "servers for your health data",
      "nights for your baseline",
      "measurements read every morning",
      "exercises in the library",
    ]);
    expect(numbersFor("fr").map((figure) => figure.label)).toEqual(NUMBERS.map((figure) => figure.label));
  });

  it("names the categories as the app does in English", () => {
    expect(Object.keys(CATEGORY_LABEL_EN)).toEqual(Object.keys(CATEGORY_LABEL));
    expect(CATEGORY_LABEL_EN).toEqual({
      optimal: "Optimal",
      normal: "Normal",
      moderateFatigue: "Moderate fatigue",
      overreached: "Overreached",
    });
  });

  it("adjusts the same session with the same numbers, and explains it in English", () => {
    for (const category of ["optimal", "normal", "moderateFatigue", "overreached"] as const) {
      const french = adjustSession(SAMPLE_PUSH, category);
      const english = adjustSession(SAMPLE_PUSH_EN, category, "en");
      const figures = (exercises: typeof SAMPLE_PUSH) => exercises.map(({ sets, reps, rpe, restSeconds }) => ({ sets, reps, rpe, restSeconds }));
      expect(figures(english.exercises)).toEqual(figures(french.exercises));
      expect(english.reasons).toHaveLength(french.reasons.length);
      expect(english.mobility).toBe(french.mobility);
    }
    expect(adjustSession(SAMPLE_PUSH_EN, "moderateFatigue", "en").reasons).toEqual([
      "Volume cut from 13 to 10 sets",
      "Effort capped at RPE 7.5",
      "Rest extended by 45 seconds",
    ]);
    expect(adjustSession(SAMPLE_PUSH_EN, "overreached", "en").reasons).toEqual([
      "Workout replaced by 20 min of mobility or rest, your choice",
    ]);
  });
});
