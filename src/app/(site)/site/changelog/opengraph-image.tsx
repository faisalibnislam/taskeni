import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "What's new in Taskeni.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("What's new in Taskeni.", "Changelog");
}
