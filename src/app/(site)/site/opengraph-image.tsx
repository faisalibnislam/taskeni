import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Taskeni: task management with every view built in";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Your team's tasks on shared boards, in five views.", "Task management for teams");
}
