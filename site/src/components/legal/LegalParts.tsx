import type { ReactNode } from "react";
import { outboundTarget } from "@/lib/analytics";
import { CONTACT_EMAIL, PRIVACY_URL } from "@/lib/config";

/** The pieces shared by the legal notice in French (/mentions-legales) and in English (/en/legal). */
export const legalLink =
  "focus-ring rounded-sm underline decoration-rule decoration-2 underline-offset-[5px] transition-colors hover:decoration-ink";

/** A link to another site, in a new tab. The privacy policy counts as `privacy-open`, any other as `outbound-click`. */
export function ExternalLink({ href, children }: { href: string; children: ReactNode }) {
  const tracking = href.startsWith(PRIVACY_URL)
    ? { "data-umami-event": "privacy-open" }
    : { "data-umami-event": "outbound-click", "data-umami-event-target": outboundTarget(href) };
  return (
    <a
      href={href}
      target="_blank"
      rel="noopener noreferrer"
      {...tracking}
      data-umami-event-placement="legal"
      className={legalLink}
    >
      {children}
    </a>
  );
}

/** The address of the publisher, or an honest placeholder until CONTACT_EMAIL is set. */
export function Email({ placeholder }: { placeholder: string }) {
  return CONTACT_EMAIL ? (
    <a
      href={`mailto:${CONTACT_EMAIL}`}
      data-umami-event="email-click"
      data-umami-event-placement="legal"
      className={legalLink}
    >
      {CONTACT_EMAIL}
    </a>
  ) : (
    <span className="text-muted">{placeholder}</span>
  );
}

export function Rubrique({
  id,
  number,
  title,
  children,
}: {
  id: string;
  number: number;
  title: string;
  children: ReactNode;
}) {
  return (
    <section
      aria-labelledby={id}
      className="grid gap-5 border-t border-rule py-10 lg:grid-cols-[minmax(0,4fr)_minmax(0,8fr)] lg:gap-12 lg:py-12"
    >
      <h2
        id={id}
        className="font-display text-[1.6rem] leading-[1.05] font-black tracking-[-0.035em] text-balance sm:text-[1.9rem]"
      >
        <span aria-hidden="true" className="mr-3 font-mono text-[13px] font-medium tracking-normal text-muted">
          {number}
        </span>
        {title}
      </h2>
      <div className="max-w-[62ch] space-y-4 text-[16px] leading-[1.75] text-ink/90">{children}</div>
    </section>
  );
}

export function Fact({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="grid gap-0.5 border-b border-rule/70 py-3 first:pt-0 last:border-b-0 sm:grid-cols-[13rem_1fr] sm:gap-6">
      <dt className="text-[14px] text-muted">{label}</dt>
      <dd>{children}</dd>
    </div>
  );
}
