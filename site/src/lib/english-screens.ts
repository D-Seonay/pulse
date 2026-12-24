import fs from "node:fs";
import path from "node:path";
import { SCREEN_NAMES, type ScreenName } from "./screens";

/**
 * The English captures placed in `<public>/screens/en/`, under the name of their French capture (today.jpg…).
 * Read at build time by next.config.ts: a file added there appears on the English page at the next deployment.
 */
export function listEnglishScreens(publicDir: string): ScreenName[] {
  return SCREEN_NAMES.filter((name) => fs.existsSync(path.join(publicDir, "screens", "en", `${name}.jpg`)));
}
