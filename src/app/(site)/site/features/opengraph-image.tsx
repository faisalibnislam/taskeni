import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Everything your team runs on, in one app.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Everything your team runs on, in one app.", "Features");
}
