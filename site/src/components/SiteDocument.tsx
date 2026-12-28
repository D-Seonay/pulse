import { Archivo, Inter, JetBrains_Mono } from "next/font/google";
import Script from "next/script";
import { ScrollDepth } from "@/components/analytics/ScrollDepth";
import { analyticsEnabled, SITE_URL, UMAMI_SCRIPT_URL, umamiScriptAttributes } from "@/lib/config";
import type { Locale } from "@/lib/i18n";
import "@/app/globals.css";

/*
 * Inter and JetBrains Mono only serve as fallbacks for SF Pro and SF Mono (globals.css, --font-sans and --font-mono):
 * without preloading, an Apple device does not download them, and the others load them as soon as text is displayed.
 */
const sans = Inter({
  variable: "--font-inter",
  subsets: ["latin"],
  preload: false,
});

const display = Archivo({
  variable: "--font-archivo",
  subsets: ["latin"],
  weight: ["800", "900"],
});

const mono = JetBrains_Mono({
  variable: "--font-jetbrains-mono",
  subsets: ["latin"],
  preload: false,
});

/**
 * The document shared by both languages: `<html lang>`, the fonts, the style sheet and the audience measurement.
 * Each language has its own root layout (`app/(fr)/layout.tsx`, `app/(en)/layout.tsx`), the only way to serve a
 * correct `lang` attribute in each page's HTML; the 404 page uses it too (`app/global-not-found.tsx`).
 * `errorReports={false}` loads the audience script without its error reports: the pages of a shared program
 * (`app/(fr-share)`, `app/(en-share)`) read a program from the address, and an error message could quote it.
 */
export function SiteDocument({
  locale,
  errorReports = true,
  children,
}: {
  locale: Locale;
  errorReports?: boolean;
  children: React.ReactNode;
}) {
  return (
    <html lang={locale} className={`${sans.variable} ${display.variable} ${mono.variable} h-full antialiased`}>
      <body className="min-h-full flex flex-col">
        {children}
        <ScrollDepth />
        {analyticsEnabled(process.env) && (
          <Script
            src={UMAMI_SCRIPT_URL}
            {...umamiScriptAttributes(SITE_URL, { errorReports })}
            strategy="afterInteractive"
          />
        )}
      </body>
    </html>
  );
}
