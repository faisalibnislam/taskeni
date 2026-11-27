import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Taskeni help center.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Taskeni help center.", "Help");
}
