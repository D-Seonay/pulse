"use client";

import { useEffect, useRef, type ReactNode } from "react";
import { trackEvent } from "@/lib/analytics";

/**
 * Wraps the FAQ's <details>. The server HTML has every answer open, so they
 * read without JavaScript (and for crawlers). Once hydrated this folds them,
 * unless the visitor asked for reduced motion: then everything stays open and
 * visible at once, the toggles still work. The panel transition only switches
 * on afterwards, so the folding itself is never animated. Opening a question sends `faq-open` with the stable key
 * of the question (`data-faq-question`, the same in both languages).
 */
export function FaqCollapse({ children, className }: { children: ReactNode; className?: string }) {
  const ref = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const element = ref.current;
    if (!element) return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    for (const details of element.querySelectorAll("details[open]")) details.removeAttribute("open");
    const id = window.setTimeout(() => element.setAttribute("data-ready", "true"), 60);
    return () => window.clearTimeout(id);
  }, []);

  useEffect(() => {
    const element = ref.current;
    if (!element) return;
    // A click on a <summary> (mouse, Enter or Space) toggles its <details> right after: closed now means opening.
    const onClick = (event: MouseEvent) => {
      const summary = event.target instanceof Element ? event.target.closest("summary") : null;
      const details = summary?.parentElement;
      if (!(details instanceof HTMLDetailsElement) || details.open) return;
      const question = details.dataset.faqQuestion;
      if (question) trackEvent("faq-open", { question });
    };
    element.addEventListener("click", onClick);
    return () => element.removeEventListener("click", onClick);
  }, []);

  return (
    <div ref={ref} className={className}>
      {children}
    </div>
  );
}
