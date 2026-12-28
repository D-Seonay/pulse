import type { Metadata } from "next";
import { SharedProgramPage } from "@/components/shared-program/SharedProgramPage";
import { sharedProgramMetadata } from "@/lib/shared-program/metadata";

export const metadata: Metadata = sharedProgramMetadata("en");

/** /en/p#v1.<data>: the program a link carries, in English. The app opens these links itself once it is installed. */
export default function EnglishSharedProgram() {
  return <SharedProgramPage locale="en" />;
}
