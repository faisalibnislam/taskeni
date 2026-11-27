import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Free for up to 10 people. Fair after that.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Free for up to 10 people. Fair after that.", "Pricing");
}
