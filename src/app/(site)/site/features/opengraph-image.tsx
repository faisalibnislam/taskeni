import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Views, time tracking, Keni AI, automations and more.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Views, time tracking, Keni AI, automations and more.", "Features");
}
