import { readFileSync } from "node:fs";
import { join } from "node:path";
import { ImageResponse } from "next/og";
import { OG_SIZE } from "@/site/og";

export const alt = "The Taskeni logo above the words Taskeni brand guidelines.";
export const size = OG_SIZE;
export const contentType = "image/png";

/* The share card draws the real logo file on Sage. The embedded metadata is dropped here only to keep the image small. */
const logo = readFileSync(join(process.cwd(), "public/brand/taskeni-logo.svg"), "utf8").replace(/<metadata>[\s\S]*?<\/metadata>/, "");
const src = `data:image/svg+xml;base64,${Buffer.from(logo).toString("base64")}`;

export default function Image() {
  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", justifyContent: "space-between", padding: 72, background: "#EEF0EE", color: "#1E2120", fontFamily: "sans-serif" }}>
        <img src={src} alt="" width={810} height={220} />
        <div style={{ display: "flex", fontSize: 64, lineHeight: 1.05, letterSpacing: -2 }}>Taskeni brand guidelines</div>
      </div>
    ),
    OG_SIZE,
  );
}
