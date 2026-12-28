import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { APP_STORE_LIVE } from "@/lib/config";
import { AppStoreBadge, BADGES } from "./AppStoreBadge";

describe("AppStoreBadge", () => {
  afterEach(cleanup);

  it("links to the App Store page once the app is live", () => {
    render(<AppStoreBadge live placement="hero" />);
    const link = screen.getByRole("link", { name: "Télécharger Pulse dans l'App Store" });
    expect(link).toHaveAttribute(
      "href",
      "https://apps.apple.com/fr/app/pulse-r%C3%A9cup%C3%A9ration-muscu/id6829265826?pt=129703446&ct=site&mt=8",
    );
    expect(link).toHaveAttribute("data-umami-event", "app-store");
    expect(link).toHaveAttribute("data-umami-event-placement", "hero");
    expect(link).toHaveAttribute("data-umami-event-locale", "fr");
    expect(screen.queryByText("Bientôt sur l'App Store")).not.toBeInTheDocument();
  });

  it("follows the language: the English artwork, an English name and the visitor's own store", () => {
    const { container } = render(<AppStoreBadge locale="en" live placement="hero" />);
    const link = screen.getByRole("link", { name: "Download Pulse on the App Store" });
    expect(link).toHaveAttribute(
      "href",
      "https://apps.apple.com/app/id6829265826?pt=129703446&ct=site&mt=8",
    );
    expect(link).toHaveAttribute("data-umami-event", "app-store");
    expect(link).toHaveAttribute("data-umami-event-locale", "en");
    expect(container.querySelector("img")).toHaveAttribute("src", "/badges/app-store-en.svg");
    expect(screen.queryByRole("link", { name: "Télécharger Pulse dans l'App Store" })).not.toBeInTheDocument();
  });

  it("counts a badge of a shared program page in the campaign of shared programs", () => {
    render(<AppStoreBadge live placement="shared-program" campaign="shared-program" />);
    const link = screen.getByRole("link", { name: "Télécharger Pulse dans l'App Store" });
    expect(link).toHaveAttribute(
      "href",
      "https://apps.apple.com/fr/app/pulse-r%C3%A9cup%C3%A9ration-muscu/id6829265826?pt=129703446&ct=shared-program&mt=8",
    );
    expect(link).toHaveAttribute("data-umami-event-placement", "shared-program");
  });

  it("keeps the French artwork on the French page", () => {
    const { container } = render(<AppStoreBadge live placement="hero" />);
    expect(container.querySelector("img")).toHaveAttribute("src", "/badges/app-store-fr.svg");
  });

  it("draws each badge at the proportions of its own artwork, which is in public/", () => {
    for (const badge of Object.values(BADGES)) {
      const svg = readFileSync(resolve(__dirname, "../../public", `.${badge.src}`), "utf8");
      const [, width, height] = /<svg[^>]* width="([\d.]+)" height="([\d.]+)"/.exec(svg)!;
      expect(badge.ratio).toBeCloseTo(Number(width) / Number(height), 5);
    }
  });

  it("says it is coming soon in English before release", () => {
    render(<AppStoreBadge locale="en" live={false} placement="hero" />);
    expect(screen.queryByRole("link")).not.toBeInTheDocument();
    expect(screen.getByText("Coming soon to the App Store")).toBeVisible();
  });

  it("is not a link before release and says it is coming soon", () => {
    render(<AppStoreBadge live={false} placement="hero" />);
    expect(screen.queryByRole("link")).not.toBeInTheDocument();
    expect(screen.getByText("Bientôt sur l'App Store")).toBeVisible();
  });

  it("follows APP_STORE_LIVE by default", () => {
    render(<AppStoreBadge placement="hero" />);
    if (APP_STORE_LIVE) {
      expect(screen.getByRole("link", { name: "Télécharger Pulse dans l'App Store" })).toBeInTheDocument();
      expect(screen.queryByText("Bientôt sur l'App Store")).not.toBeInTheDocument();
    } else {
      expect(screen.queryByRole("link")).not.toBeInTheDocument();
      expect(screen.getByText("Bientôt sur l'App Store")).toBeVisible();
    }
  });
});
