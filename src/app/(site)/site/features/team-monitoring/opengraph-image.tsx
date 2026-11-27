import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "See who's on track, who's stuck and who has too much.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("See who's on track, who's stuck and who has too much.", "Team monitoring");
}
