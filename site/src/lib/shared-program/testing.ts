// Test helpers for shared program links. Nothing here ships in a page: the reader of the site only inflates.
import { deflateRawSync, inflateRawSync } from "node:zlib";
import type { SharedProgram } from "./program";
import { sessionsPerWeek } from "./text";

const jsonBytesOf = (payload: unknown) => new TextEncoder().encode(JSON.stringify(payload));

/** A version 1 fragment around `bytes`: deflated, then written in base64url without padding. */
export function fragmentForBytes(bytes: Uint8Array): string {
  return `v1.${deflateRawSync(bytes).toString("base64url")}`;
}

/** The fragment of a link that carries `payload`. Two encoders may write different characters for the same content. */
export function fragmentFor(payload: unknown): string {
  return fragmentForBytes(jsonBytesOf(payload));
}

/**
 * The fragment of a link that carries `payload` stored without compression: DEFLATE then adds five bytes to the JSON,
 * so the length of the fragment follows the length of the content, to the character.
 */
export function storedFragmentFor(payload: unknown): string {
  return `v1.${deflateRawSync(jsonBytesOf(payload), { level: 0 }).toString("base64url")}`;
}

/** What a version 1 fragment carries, inflated here and not by the reader of the site. */
export function payloadOf(fragment: string): unknown {
  return JSON.parse(inflateRawSync(Buffer.from(fragment.slice("v1.".length), "base64url")).toString("utf8"));
}

/** What `fixtures.json` and `app-links.json` say of the program a link carries. */
export type Facts = { name: string; days: number; sessionsPerWeek: number; exercises: number };

/** The same facts, counted on what a reader found. */
export function factsOf(program: SharedProgram): Facts {
  return {
    name: program.name,
    days: program.days.length,
    sessionsPerWeek: sessionsPerWeek(program),
    exercises: program.days.reduce((sum, day) => sum + (day.kind === "strength" ? day.exercises.length : 0), 0),
  };
}

/** A small program whose JSON is exactly `bytes` long: `later`, a key no version reads, pads it. */
export function programOfJsonBytes(bytes: number, name = "Programme") {
  const content = (padding: number) => ({
    n: name,
    w: [0, null, null, null, null, null, null],
    d: [{ n: "Jour", x: [] }],
    later: "a".repeat(padding),
  });
  return content(bytes - jsonBytesOf(content(0)).byteLength);
}

/** The link of the example below, as the design document gives it (§5.2): the first fixture of both sides. */
export const EXAMPLE_FRAGMENT =
  "v1.RU9BTsMwEPxKtOcNOKGtio89II4cuEU-OMZKI7mOsWOgivJ3xkopF69nd2Z2diFPkl51nqvH6qQTMX2T7AT77Bw3W7mhVjF9YLjcNWD_oNFRb7051yHalOpex946R7zjAzeCj9y0QjE8nwps9nx82PNBKLXyZrXt3ZxCTuc6BwK5CPE839Z3XVEjRIeB-Cvq3-ZlmubRD7CKJBe6omV1ugJfSO7EuiK_ued_H6MebHXRY5o8OAEkcnouURL-OGo0NiSCyn5iZnTvbCFqgC8b59Fo95bLpRQH9HIINgKMHlta3EgxkUR8MhPJOWa7qvUX";

/** The example of the design document (docs/superpowers/specs/2026-12-26-program-share-link-design.md, §5.2). */
export const EXAMPLE_PAYLOAD = {
  n: "Haut / Bas",
  w: [0, null, 1, null, 0, null, 2],
  d: [
    {
      n: "Haut",
      x: [
        ["bench-press-barbell", 4, 6, 10, 8, 120],
        [0, 3, 10, 15, 8.5, 60],
      ],
    },
    {
      n: "Bas",
      x: [
        [
          "push-up",
          3,
          8,
          12,
          8,
          90,
          null,
          [
            [10, 12],
            [8, 10],
            [8, 10],
          ],
        ],
      ],
    },
    { n: "Footing", r: { y: "easy", m: 40 } },
  ],
  c: [
    {
      n: "Tirage maison",
      pm: "lats",
      sm: ["biceps"],
      eq: "cable",
      pa: "verticalPull",
      rg: "upper",
      inc: 2.5,
      rs: 90,
      co: true,
    },
  ],
};
