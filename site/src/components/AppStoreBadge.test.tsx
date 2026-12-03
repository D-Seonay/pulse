import { cleanup, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it } from "vitest";
import { APP_STORE_LIVE } from "@/lib/config";
import { AppStoreBadge } from "./AppStoreBadge";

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
    expect(screen.queryByText("Bientôt sur l'App Store")).not.toBeInTheDocument();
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
