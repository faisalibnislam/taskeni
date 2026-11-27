import { ogImage, OG_SIZE } from "@/site/og";

export const alt = "Taskeni for Mac, Windows, Linux, iPhone, iPad and Android.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return ogImage("Taskeni for Mac, Windows, Linux, iPhone, iPad and Android.", "Apps");
}
