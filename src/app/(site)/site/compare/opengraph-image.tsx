import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "How Taskeni compares.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("How Taskeni compares.", "Compare");
}
