import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "How Taskeni keeps your work safe.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("How Taskeni keeps your work safe.", "Security");
}
