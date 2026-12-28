import { APP_URL_SCHEME } from "@/lib/config";
import { parseSharedProgram, SHARE_LIMITS, type SharedProgram } from "./program";

/**
 * What a page finds in the fragment of its address:
 * - `program`: a version 1 link, with the program it carries;
 * - `newer`: a link written by a later version of the app;
 * - `unreadable`: anything else (no fragment, a link cut short, a limit exceeded…);
 * - `unsupported`: the browser cannot inflate the link, which may well be valid.
 */
export type ShareLinkOutcome =
  | { kind: "program"; program: SharedProgram }
  | { kind: "newer" }
  | { kind: "unreadable" }
  | { kind: "unsupported" };

/** The version of the format this reader knows: the `1` of `v1.<data>`. */
const FORMAT_VERSION = 1;
const VERSION_PREFIX = /^v(\d+)\./;
/** The alphabet of RFC 4648 §5. Padding is not written in a link. */
const BASE64URL = /^[A-Za-z0-9_-]*$/;

const UNREADABLE: ShareLinkOutcome = { kind: "unreadable" };

/** The bytes written in base64url without padding, or `null` when the text is something else. */
function bytesOfBase64url(text: string): Uint8Array<ArrayBuffer> | null {
  // Four characters make three bytes: one character left over makes none.
  if (!BASE64URL.test(text) || text.length % 4 === 1) return null;
  const binary = atob(text.replace(/-/g, "+").replace(/_/g, "/"));
  return Uint8Array.from(binary, (character) => character.charCodeAt(0));
}

/** A stream that inflates raw DEFLATE (RFC 1951), or `null` in a browser that has none. */
function rawInflater(): DecompressionStream | null {
  try {
    return new DecompressionStream("deflate-raw");
  } catch {
    return null;
  }
}

/**
 * The inflated bytes, or `null` when the data is not raw DEFLATE or inflates to more than `limit` bytes.
 * Reading stops as soon as the limit is passed: a few hundred characters can stand for gigabytes.
 */
async function inflate(inflater: DecompressionStream, data: Uint8Array<ArrayBuffer>, limit: number) {
  const writer = inflater.writable.getWriter();
  // A failure of the writing side also fails the reading side, which is where it is handled.
  writer.write(data).catch(() => {});
  writer.close().catch(() => {});
  const reader = inflater.readable.getReader();
  const chunks: Uint8Array[] = [];
  let length = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      length += value.byteLength;
      if (length > limit) {
        reader.cancel().catch(() => {});
        return null;
      }
      chunks.push(value);
    }
  } catch {
    return null;
  }
  const bytes = new Uint8Array(length);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return bytes;
}

/**
 * Reads the link of a shared program: `fragment` is what follows `#` in the address. Nothing else of the address
 * counts, so the same link reads the same way on both pages and whatever an app adds before the `#`.
 * Everything happens in the browser: nothing is fetched. Never rejects.
 */
export async function readShareLink(fragment: string): Promise<ShareLinkOutcome> {
  try {
    const prefix = VERSION_PREFIX.exec(fragment);
    if (!prefix) return UNREADABLE;
    const version = Number(prefix[1]);
    if (version > FORMAT_VERSION) return { kind: "newer" };
    // The length is checked before anything is decoded or inflated.
    if (version < FORMAT_VERSION || fragment.length > SHARE_LIMITS.fragmentLength) return UNREADABLE;
    const data = bytesOfBase64url(fragment.slice(prefix[0].length));
    if (!data) return UNREADABLE;
    const inflater = rawInflater();
    if (!inflater) return { kind: "unsupported" };
    const json = await inflate(inflater, data, SHARE_LIMITS.jsonBytes);
    if (!json) return UNREADABLE;
    const text = new TextDecoder("utf-8", { fatal: true }).decode(json);
    const program = parseSharedProgram(JSON.parse(text));
    return program ? { kind: "program", program } : UNREADABLE;
  } catch {
    return UNREADABLE;
  }
}

/** The address the app opens from the page (« J'ai déjà Pulse »): the same fragment, on the scheme of the app. */
export function appLinkFor(fragment: string): string {
  return `${APP_URL_SCHEME}://program#${fragment}`;
}
