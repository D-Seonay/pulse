import { readFileSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { GET } from "@/app/.well-known/apple-app-site-association/route";
import { APP_URL_SCHEME, APPLE_APP_ID } from "./config";
import { SHARED_PROGRAM_PATH } from "./i18n";

/** The worktree root: this file lives in site/src/lib. */
const ROOT = path.resolve(import.meta.dirname, "../../..");
const read = (relative: string) => readFileSync(path.join(ROOT, relative), "utf8");

describe("the associated domain file", () => {
  it("answers 200 as JSON, the only form iOS accepts", () => {
    const response = GET();
    expect(response.status).toBe(200);
    expect(response.headers.get("content-type")).toBe("application/json");
  });

  it("opens Pulse on the two pages of a shared program, and on nothing else", async () => {
    expect(SHARED_PROGRAM_PATH).toEqual({ fr: "/p", en: "/en/p" });
    expect(await GET().json()).toEqual({
      applinks: {
        details: [{ appIDs: ["UP9NVJDBKA.fr.seonay.pulse"], components: [{ "/": "/p" }, { "/": "/en/p" }] }],
      },
    });
  });

  it("names the app by the team and the bundle identifier of the Xcode project", () => {
    const [team, ...bundle] = APPLE_APP_ID.split(".");
    const project = read("Pulse.xcodeproj/project.pbxproj");
    expect(project).toContain(`DEVELOPMENT_TEAM = ${team};`);
    expect(project).toContain(`PRODUCT_BUNDLE_IDENTIFIER = ${bundle.join(".")};`);
  });

  it("knows the address scheme the app registers", () => {
    const schemes = /<key>CFBundleURLSchemes<\/key>\s*<array>([\s\S]*?)<\/array>/.exec(read("Pulse/Info.plist"))?.[1];
    expect(schemes).toContain(`<string>${APP_URL_SCHEME}</string>`);
  });
});
