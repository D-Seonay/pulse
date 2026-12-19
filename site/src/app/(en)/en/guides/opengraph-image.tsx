import { OG_CONTENT_TYPE, OG_SIZE, ogCard } from "@/lib/og-image";

/*
 * L'image de partage de la page anglaise des guides. Celle de l'accueil ne descend pas aux pages filles : sans ce
 * fichier, la page n'avait aucune og:image (vérifié dans le HTML du build).
 */
export const alt = "Pulse guides on recovery and strength training";
export const size = OG_SIZE;
export const contentType = OG_CONTENT_TYPE;

export default function Image() {
  return ogCard({ title: ["Guides", "Pulse"], caption: "Recovery and strength training, backed by research", titleSize: 120 });
}
