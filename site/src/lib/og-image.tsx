import { readFile } from "node:fs/promises";
import path from "node:path";
import { cacheLife } from "next/cache";
import { ImageResponse } from "next/og";
import type { Locale } from "./i18n";

export const OG_SIZE = { width: 1200, height: 630 };
export const OG_CONTENT_TYPE = "image/png";
const size = OG_SIZE;

/** Le titre du héros et sa légende, dans chaque langue, et le texte alternatif de la carte. */
export const OG_TEXT: Record<Locale, { alt: string; title: [string, string]; caption: string }> = {
  fr: {
    alt: "Pulse : ta nuit décide de ta séance. Un score de récupération chaque matin.",
    title: ["Ta nuit décide", "de ta séance."],
    caption: "Ton score de récupération, chaque matin.",
  },
  en: {
    alt: "Pulse: your night decides your workout. A recovery score every morning.",
    title: ["Your night decides", "your workout."],
    caption: "Your recovery score, every morning.",
  },
};

const PAPER = "#efece5";
const INK = "#141414";
const MUTED = "#68655f";
// Le rouge posé sur le papier, celui de l'app en mode clair (--color-signal-paper de globals.css).
const SIGNAL = "#c02b08";

/**
 * Open Graph card, drawn at build time. No remote font or image: the icon is
 * read from public/ and the type is the default face bundled with next/og.
 * Paper, a halftone screen swelling toward the right, the icon, the hero title.
 * Each language has its route (app/(fr)/opengraph-image.tsx, app/(en)/en/opengraph-image.tsx),
 * which calls `ogImage` with its locale.
 */
const CELL = 24;
const DOTS = (() => {
  const dots: { key: string; x: number; y: number; r: number }[] = [];
  const cols = Math.ceil(size.width / CELL) + 1;
  const rows = Math.ceil(size.height / CELL) + 1;
  for (let row = 0; row < rows; row++) {
    for (let col = 0; col < cols; col++) {
      const x = col * CELL + (row % 2 === 0 ? 0 : CELL / 2);
      const y = row * CELL;
      // Darkness grows from x = 720 to the right edge, and a little toward the bottom.
      const dark = Math.min(1, Math.max(0, (x - 720) / 480)) * (0.55 + 0.45 * (y / size.height));
      const r = Math.pow(dark, 1.1) * (CELL / 2) * 0.82;
      if (r >= 0.8) dots.push({ key: `${row}-${col}`, x, y, r });
    }
  }
  return dots;
})();

async function readIcon() {
  "use cache";
  cacheLife("max");
  const icon = await readFile(path.join(process.cwd(), "public/icon/light-1024.png"));
  return `data:image/png;base64,${icon.toString("base64")}`;
}

export async function ogImage(locale: Locale) {
  const text = OG_TEXT[locale];
  return ogCard({ title: text.title, caption: text.caption });
}

/**
 * The card itself, for any two-line title: the home pages pass their hero, each guide its own title
 * (app/(fr)/guides/[slug]/opengraph-image.tsx). A smaller title size keeps longer guide lines inside the card.
 */
export async function ogCard({
  title,
  caption,
  titleSize = 120,
}: {
  title: [string, string];
  caption: string;
  titleSize?: number;
}) {
  const iconSrc = await readIcon();
  const text = { title, caption };

  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          position: "relative",
          background: PAPER,
          color: INK,
        }}
      >
        {/* Halftone screen: dots swell toward the right edge and the bottom, like a print left in the developer. */}
        {DOTS.map((dot) => (
          <div
            key={dot.key}
            style={{
              position: "absolute",
              left: dot.x - dot.r,
              top: dot.y - dot.r,
              width: dot.r * 2,
              height: dot.r * 2,
              borderRadius: dot.r,
              background: INK,
            }}
          />
        ))}

        <div
          style={{
            position: "relative",
            display: "flex",
            flexDirection: "column",
            justifyContent: "space-between",
            width: "100%",
            height: "100%",
            padding: "64px 72px",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 20 }}>
            {/* next/og dessine avec des balises HTML : next/image n'y a pas cours. */}
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img src={iconSrc} width={88} height={88} alt="" style={{ borderRadius: 20 }} />
            <div style={{ display: "flex", fontSize: 52, letterSpacing: -2, WebkitTextStroke: `1.5px ${INK}` }}>
              Pulse
            </div>
          </div>

          <div style={{ display: "flex", flexDirection: "column" }}>
            <div
              style={{
                display: "flex",
                flexDirection: "column",
                fontSize: titleSize,
                lineHeight: 0.95,
                letterSpacing: -titleSize / 20,
                WebkitTextStroke: `3px ${INK}`,
              }}
            >
              <div style={{ display: "flex" }}>{text.title[0]}</div>
              <div style={{ display: "flex" }}>{text.title[1]}</div>
            </div>
            <div style={{ display: "flex", alignItems: "center", gap: 14, marginTop: 36, fontSize: 30, color: MUTED }}>
              <div style={{ display: "flex", width: 16, height: 16, borderRadius: 8, background: SIGNAL }} />
              <div style={{ display: "flex" }}>{text.caption}</div>
            </div>
          </div>
        </div>
      </div>
    ),
    { ...size },
  );
}
