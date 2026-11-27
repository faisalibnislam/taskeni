import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Talk to a person at Taskeni.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Talk to a person at Taskeni.", "Contact");
}
