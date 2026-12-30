import { ImageResponse } from "next/og";
import { LOGO_SRC, OG_SIZE } from "@/site/og";

export const alt = "The Taskeni logo above the words Taskeni brand guidelines.";
export const size = OG_SIZE;
export const contentType = "image/png";

export default function Image() {
  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", justifyContent: "space-between", padding: 72, background: "#EEF0EE", color: "#1E2120", fontFamily: "sans-serif" }}>
        <img src={LOGO_SRC} alt="" width={810} height={220} />
        <div style={{ display: "flex", fontSize: 64, lineHeight: 1.05, letterSpacing: -2 }}>Taskeni brand guidelines</div>
      </div>
    ),
    OG_SIZE,
  );
}
