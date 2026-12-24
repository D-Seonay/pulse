import { OG_CONTENT_TYPE, OG_SIZE, ogCard } from "@/lib/og-image";

/*
 * The share image of the English guides page. The home page's image is not inherited by child pages: without this
 * file, the page had no og:image (checked in the build's HTML).
 */
export const alt = "Pulse guides on recovery and strength training";
export const size = OG_SIZE;
export const contentType = OG_CONTENT_TYPE;

export default function Image() {
  return ogCard({ title: ["Guides", "Pulse"], caption: "Recovery and strength training, backed by research", titleSize: 120 });
}
