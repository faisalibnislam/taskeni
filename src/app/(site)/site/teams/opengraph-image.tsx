import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Task management for every kind of team.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Task management for every kind of team.", "Teams");
}
