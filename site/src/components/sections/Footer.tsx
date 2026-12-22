import Link from "next/link";
import { outboundTarget } from "@/lib/analytics";
import { CONTACT_EMAIL, PRIVACY_PATH, STUDIO_URL, SUPPORT_PATH } from "@/lib/config";
import { HOME_PATH, LEGAL_PATH, type Locale } from "@/lib/i18n";
import { COPY, linkHref } from "./copy";

export const MEDICAL_DISCLAIMER = COPY.fr.footer.disclaimer;

const linkClass =
  "focus-ring rounded-sm text-[15px] text-paper/80 underline decoration-transparent decoration-2 underline-offset-[6px] transition-colors hover:text-paper hover:decoration-paper/60";

function Column({ title, children }: { title: string; children: React.ReactNode }) {
  return (
    <div>
      <h2 className="font-mono text-[11px] tracking-[0.18em] text-paper/60 uppercase">{title}</h2>
      <ul className="mt-4 grid gap-2.5">{children}</ul>
    </div>
  );
}

/**
 * Footer, outside <main>. It continues the ink of the final call: the studio
 * signature, three columns (the contact one only exists when CONTACT_EMAIL is
 * set, never a made-up address), the medical notice, and the name of the app
 * as an end title in halftone dots, cropped by the edge of the page.
 * `anchorBase="/"` makes the section links work from the other pages.
 * The privacy policy and the support page are linked by the addresses of the
 * site (/confidentialite, /support, /en/privacy, /en/support), which redirect
 * to the pages GitHub Pages serves: the footer never shows the repository's name.
 * Every link here opens a new tab or loads a whole page, so Umami tracks the clicks through `data-umami-event`.
 */
export function Footer({
  anchorBase = "",
  locale = "fr",
  otherLanguageHref,
}: {
  anchorBase?: string;
  locale?: Locale;
  /** The page in the other language, when it exists; the other home page otherwise. */
  otherLanguageHref?: string;
} = {}) {
  const copy = COPY[locale].footer;
  const other = COPY[locale].otherLanguage;
  return (
    <footer className="focus-on-ink relative isolate overflow-clip border-t border-paper/15 bg-ink text-paper">
      <div className="relative mx-auto max-w-6xl px-4 pt-16 sm:px-6 sm:pt-20">
        <div className="grid gap-14 lg:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] lg:gap-20">
          <div>
            <a
              href={STUDIO_URL}
              target="_blank"
              rel="noopener noreferrer"
              data-umami-event="outbound-click"
              data-umami-event-target={outboundTarget(STUDIO_URL)}
              data-umami-event-placement="footer"
              className="focus-ring inline-block rounded-sm font-display text-[clamp(1.6rem,1.2rem+1.6vw,2.4rem)] leading-[1] font-black tracking-[-0.04em] text-balance underline decoration-paper/25 decoration-2 underline-offset-[8px] transition-colors hover:decoration-paper"
            >
              {copy.signature}
            </a>
            <p className="mt-6 max-w-[46ch] text-[14px] leading-relaxed text-paper/70">{copy.disclaimer}</p>
          </div>

          <nav
            aria-label={copy.label}
            className={["grid gap-10 sm:gap-8", CONTACT_EMAIL ? "sm:grid-cols-3" : "sm:grid-cols-2"].join(" ")}
          >
            <Column title={copy.product}>
              {COPY[locale].nav.links.map((link) => (
                <li key={link.href}>
                  <a href={linkHref(anchorBase, link.href)} className={linkClass}>
                    {link.label}
                  </a>
                </li>
              ))}
            </Column>
            <Column title={copy.legal}>
              <li>
                <Link href={LEGAL_PATH[locale]} className={linkClass}>
                  {copy.legalNotice}
                </Link>
              </li>
              <li>
                <a
                  href={PRIVACY_PATH[locale]}
                  target="_blank"
                  rel="noopener noreferrer"
                  data-umami-event="privacy-open"
                  data-umami-event-placement="footer"
                  className={linkClass}
                >
                  {copy.privacyPolicy}
                </a>
              </li>
              <li>
                <a
                  href={SUPPORT_PATH[locale]}
                  target="_blank"
                  rel="noopener noreferrer"
                  data-umami-event="support-open"
                  data-umami-event-placement="footer"
                  className={linkClass}
                >
                  {copy.support}
                </a>
              </li>
            </Column>
            {CONTACT_EMAIL ? (
              <Column title={copy.contact}>
                <li>
                  <a
                    href={`mailto:${CONTACT_EMAIL}`}
                    data-umami-event="email-click"
                    data-umami-event-placement="footer"
                    className={linkClass}
                  >
                    {CONTACT_EMAIL}
                  </a>
                </li>
              </Column>
            ) : null}
          </nav>
        </div>

        <p className="mt-14 flex flex-wrap items-baseline justify-between gap-x-8 gap-y-3 text-[13px] text-paper/60">
          <span>{copy.copyright}</span>
          <a
            href={otherLanguageHref ?? HOME_PATH[other.locale]}
            lang={other.locale}
            hrefLang={other.locale}
            data-umami-event="locale-switch"
            data-umami-event-locale={other.locale}
            data-umami-event-placement="footer"
            className={linkClass}
          >
            {other.label}
          </a>
        </p>
      </div>

      <p aria-hidden="true" className="footer-wordmark">
        Pulse
      </p>
    </footer>
  );
}
