import { APPLE_APP_ID } from "@/lib/config";
import { LOCALES, SHARED_PROGRAM_PATH } from "@/lib/i18n";

/**
 * The associated domain file. iOS fetches it when Pulse is installed or updated; from then on, a tap on one of the
 * addresses listed here opens the app instead of the browser. Only the two pages of a shared program are listed:
 * every other page of the site keeps opening in the browser.
 *
 * iOS wants this exact address, an answer 200 without a redirect, and JSON. The app side is the entitlement
 * `applinks:pulserecovery.app` of the Pulse target.
 */
export function GET() {
  const association = {
    applinks: {
      details: [
        {
          appIDs: [APPLE_APP_ID],
          components: LOCALES.map((locale) => ({ "/": SHARED_PROGRAM_PATH[locale] })),
        },
      ],
    },
  };
  return new Response(JSON.stringify(association), { headers: { "content-type": "application/json" } });
}
