import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Taskeni for Mac, iPhone and iPad.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Taskeni for Mac, iPhone and iPad.", "Apps");
}
