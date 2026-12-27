// @vitest-environment node
import { deflateRawSync } from "node:zlib";
import { afterEach, describe, expect, it, vi } from "vitest";
import { SITE_URL } from "@/lib/config";
import { SHARED_PROGRAM_PATH } from "@/lib/i18n";
import fixtures from "./fixtures.json";
import { parseSharedProgram, SHARE_LIMITS, type SharedProgram } from "./program";
import { appLinkFor, readShareLink } from "./read";
import { EXAMPLE_FRAGMENT, EXAMPLE_PAYLOAD, fragmentFor, fragmentForBytes } from "./testing";
import { sessionsPerWeek } from "./text";

type Facts = { name: string; days: number; sessionsPerWeek: number; exercises: number };
type Fixture = { name: string; fragment: string; outcome: string; program?: Facts };

const FIXTURES: Fixture[] = fixtures;

/** The longest address a link can have: the English page. */
const ADDRESS_START = `${SITE_URL}${SHARED_PROGRAM_PATH.en}#`;
const addressLengthOf = (fragment: string) => ADDRESS_START.length + fragment.length;
const read = (fragment: string) => readShareLink(fragment, addressLengthOf(fragment));

async function programOf(fragment: string, addressLength = addressLengthOf(fragment)): Promise<SharedProgram> {
  const outcome = await readShareLink(fragment, addressLength);
  if (outcome.kind !== "program") throw new Error(`A program was expected, the link is ${outcome.kind}.`);
  return outcome.program;
}

function factsOf(program: SharedProgram): Facts {
  return {
    name: program.name,
    days: program.days.length,
    sessionsPerWeek: sessionsPerWeek(program),
    exercises: program.days.reduce((sum, day) => sum + (day.kind === "strength" ? day.exercises.length : 0), 0),
  };
}

const encoded = (text: string) => new TextEncoder().encode(text);

const MINIMAL_CONTENT = { n: "Programme ?", w: [0, null, null, null, null, null, null], d: [{ n: "Jour", x: [] }] };

/** The JSON of `content`, with the `?` of its name replaced by a byte no UTF-8 text holds. */
function withAByteThatIsNotUtf8(content: typeof MINIMAL_CONTENT): Uint8Array {
  const bytes = encoded(JSON.stringify(content));
  bytes[bytes.indexOf("?".charCodeAt(0))] = 0xff;
  return bytes;
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe("the links both sides read (fixtures.json)", () => {
  it("start with the example of the design document", () => {
    expect(FIXTURES[0].fragment).toBe(EXAMPLE_FRAGMENT);
  });

  it("hold the six programs bundled with the app, the limits and the three outcomes", () => {
    expect(FIXTURES.filter((fixture) => fixture.name.startsWith("The bundled program"))).toHaveLength(6);
    expect(new Set(FIXTURES.map((fixture) => fixture.outcome))).toEqual(new Set(["program", "newer", "unreadable"]));
    expect(new Set(FIXTURES.map((fixture) => fixture.name)).size).toBe(FIXTURES.length);
  });

  it.each(FIXTURES)("$name", async ({ fragment, outcome, program }) => {
    const result = await read(fragment);
    expect(result.kind).toBe(outcome);
    if (program) expect(result.kind === "program" && factsOf(result.program)).toEqual(program);
  });

  it("keep every program within the longest address", () => {
    for (const fixture of FIXTURES.filter((fixture) => fixture.outcome === "program")) {
      expect(addressLengthOf(fixture.fragment), fixture.name).toBeLessThanOrEqual(SHARE_LIMITS.addressLength);
    }
  });

  it("refuse the long program for the length of its address alone", async () => {
    const long = FIXTURES.find((fixture) => fixture.name.includes("longer than 8,000 characters"));
    if (!long) throw new Error("The fixture of the long address is missing.");
    expect((await read(long.fragment)).kind).toBe("unreadable");
    // The same link, read as if its address were short enough, is a program at every other limit.
    expect(factsOf(await programOf(long.fragment, SHARE_LIMITS.addressLength))).toMatchObject({
      days: SHARE_LIMITS.days,
      exercises: SHARE_LIMITS.days * SHARE_LIMITS.exercisesPerDay,
    });
  });
});

describe("readShareLink", () => {
  it("reads the link of the design document as its content", async () => {
    expect(await programOf(EXAMPLE_FRAGMENT)).toEqual(parseSharedProgram(EXAMPLE_PAYLOAD));
  });

  it("reads the same program from other characters: two encoders need not write the same link", async () => {
    const { w, d, c, n } = EXAMPLE_PAYLOAD;
    const json = encoded(JSON.stringify({ c, d, w, n }, null, 2));
    const stored = `v1.${deflateRawSync(json, { level: 0 }).toString("base64url")}`;
    expect(stored).not.toBe(EXAMPLE_FRAGMENT);
    expect(stored.length).toBeGreaterThan(EXAMPLE_FRAGMENT.length);
    expect(await programOf(stored)).toEqual(await programOf(EXAMPLE_FRAGMENT));
  });

  it("keeps accents, emoji and other scripts in the names", async () => {
    const content = {
      n: "Séance épaules 💪 — دفع",
      w: [0, null, null, null, null, null, null],
      d: [{ n: "Übung 日本語", x: [[0, 3, 8, 12, 8, 90]] }],
      c: [{ n: "Tirage à la poulie 🏋️‍♀️" }],
    };
    const program = await programOf(fragmentFor(content));
    expect(program.name).toBe("Séance épaules 💪 — دفع");
    expect(program.days[0]).toMatchObject({
      name: "Übung 日本語",
      exercises: [{ source: { kind: "custom", name: "Tirage à la poulie 🏋️‍♀️", timed: false } }],
    });
  });

  it.each([
    ["no fragment", ""],
    ["a version without data", "v1."],
    ["a version without its dot", "v1"],
    ["data without a version", EXAMPLE_FRAGMENT.slice(3)],
    ["an uppercase V", `V${EXAMPLE_FRAGMENT.slice(1)}`],
    ["version 0", `v0.${EXAMPLE_FRAGMENT.slice(3)}`],
    ["a sign before the version", `v-1.${EXAMPLE_FRAGMENT.slice(3)}`],
    ["characters outside base64url", "v1.@@"],
    ["a space in the data", `${EXAMPLE_FRAGMENT.slice(0, 40)} ${EXAMPLE_FRAGMENT.slice(40)}`],
    ["a line break at the end", `${EXAMPLE_FRAGMENT}\n`],
    ["padding", "v1.AwA="],
    ["one character of data, which is no byte", "v1.A"],
    ["data that is not DEFLATE", "v1.bm90IGRlZmxhdGU"],
    ["DEFLATE of text that is not JSON", fragmentForBytes(encoded("hello"))],
    ["DEFLATE of a program whose name is not UTF-8", fragmentForBytes(withAByteThatIsNotUtf8(MINIMAL_CONTENT))],
    ["DEFLATE of a JSON list", fragmentForBytes(encoded("[]"))],
    ["DEFLATE of nothing", fragmentForBytes(new Uint8Array())],
    ["a valid JSON that is not a program", fragmentFor({ n: "Programme" })],
  ])("finds %s unreadable", async (_, fragment) => {
    expect(await read(fragment)).toEqual({ kind: "unreadable" });
  });

  it.each(["v2.x", "v10.x", `v2.${EXAMPLE_FRAGMENT.slice(3)}`, "v2.", `v${"9".repeat(400)}.x`])(
    "says %s comes from a newer version",
    async (fragment) => {
      expect(await read(fragment)).toEqual({ kind: "newer" });
    },
  );

  it("says a newer version is newer even when the address is long", async () => {
    expect(await readShareLink(`v2.${"A".repeat(9000)}`, 9100)).toEqual({ kind: "newer" });
  });

  it(`reads an address of ${SHARE_LIMITS.addressLength} characters and refuses one more`, async () => {
    expect((await readShareLink(EXAMPLE_FRAGMENT, SHARE_LIMITS.addressLength)).kind).toBe("program");
    expect(await readShareLink(EXAMPLE_FRAGMENT, SHARE_LIMITS.addressLength + 1)).toEqual({ kind: "unreadable" });
  });

  it("finds a link cut short unreadable, wherever it is cut", async () => {
    const cuts = Array.from({ length: EXAMPLE_FRAGMENT.length }, (_, length) => EXAMPLE_FRAGMENT.slice(0, length));
    const kinds = await Promise.all(cuts.map(async (cut) => (await read(cut)).kind));
    expect(kinds.filter((kind) => kind !== "unreadable")).toEqual([]);
    expect(kinds).toHaveLength(EXAMPLE_FRAGMENT.length);
  });

  it(`reads a JSON of ${SHARE_LIMITS.jsonBytes} bytes and refuses one byte more`, async () => {
    const content = (padding: number) => ({
      n: "Programme",
      w: [0, null, null, null, null, null, null],
      d: [{ n: "Jour", x: [] }],
      later: "a".repeat(padding),
    });
    const empty = encoded(JSON.stringify(content(0))).byteLength;
    const atTheLimit = content(SHARE_LIMITS.jsonBytes - empty);
    expect(encoded(JSON.stringify(atTheLimit)).byteLength).toBe(SHARE_LIMITS.jsonBytes);
    expect((await read(fragmentFor(atTheLimit))).kind).toBe("program");
    expect(await read(fragmentFor(content(SHARE_LIMITS.jsonBytes - empty + 1)))).toEqual({ kind: "unreadable" });
  });

  it("stops inflating a link that would fill the memory", async () => {
    const bomb = fragmentForBytes(new Uint8Array(2_000_000));
    expect(addressLengthOf(bomb)).toBeLessThan(SHARE_LIMITS.addressLength);
    expect(await read(bomb)).toEqual({ kind: "unreadable" });
  });

  it("stops reading as soon as the limit is passed", async () => {
    const chunkBytes = 40_000;
    const chunks = 100;
    let pulled = 0;
    let cancelled = false;
    vi.stubGlobal(
      "DecompressionStream",
      class {
        writable = new WritableStream<Uint8Array>();
        // Four million bytes, handed over one chunk at a time, and only when the reader asks.
        readable = new ReadableStream<Uint8Array>(
          {
            pull(controller) {
              if (pulled === chunks) return controller.close();
              pulled += 1;
              controller.enqueue(new Uint8Array(chunkBytes));
            },
            cancel() {
              cancelled = true;
            },
          },
          { highWaterMark: 0 },
        );
      },
    );
    expect(await read(EXAMPLE_FRAGMENT)).toEqual({ kind: "unreadable" });
    expect(pulled).toBe(Math.floor(SHARE_LIMITS.jsonBytes / chunkBytes) + 1);
    expect(cancelled).toBe(true);
  });

  it("says the browser cannot read links when it has no DecompressionStream", async () => {
    vi.stubGlobal("DecompressionStream", undefined);
    expect(await read(EXAMPLE_FRAGMENT)).toEqual({ kind: "unsupported" });
  });

  it("says the browser cannot read links when it inflates other formats only", async () => {
    vi.stubGlobal(
      "DecompressionStream",
      class {
        constructor(format: string) {
          if (format === "deflate-raw") throw new TypeError(`Unsupported compression format: '${format}'`);
        }
      },
    );
    expect(await read(EXAMPLE_FRAGMENT)).toEqual({ kind: "unsupported" });
  });

  it("still tells a broken link from a browser that cannot read links", async () => {
    vi.stubGlobal("DecompressionStream", undefined);
    expect(await read("v1.@@")).toEqual({ kind: "unreadable" });
    expect(await read("v2.x")).toEqual({ kind: "newer" });
  });

  it("finds the link unreadable when the browser fails while inflating", async () => {
    vi.stubGlobal(
      "DecompressionStream",
      class {
        writable = new WritableStream<Uint8Array>();
        readable = new ReadableStream<Uint8Array>({
          start(controller) {
            controller.error(new Error("The browser gave up."));
          },
        });
      },
    );
    expect(await read(EXAMPLE_FRAGMENT)).toEqual({ kind: "unreadable" });
  });
});

describe("appLinkFor", () => {
  it("is the address the app opens, with the same fragment", () => {
    expect(appLinkFor(EXAMPLE_FRAGMENT)).toBe(`fr.seonay.pulse://program#${EXAMPLE_FRAGMENT}`);
  });
});
