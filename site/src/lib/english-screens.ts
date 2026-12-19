import fs from "node:fs";
import path from "node:path";
import { SCREEN_NAMES, type ScreenName } from "./screens";

/**
 * Les captures anglaises posées dans `<public>/screens/en/`, sous le nom de leur capture française (today.jpg…).
 * Lu au build par next.config.ts : un fichier ajouté là apparaît sur la page anglaise au déploiement suivant.
 */
export function listEnglishScreens(publicDir: string): ScreenName[] {
  return SCREEN_NAMES.filter((name) => fs.existsSync(path.join(publicDir, "screens", "en", `${name}.jpg`)));
}
