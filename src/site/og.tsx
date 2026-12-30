import { readFileSync } from "node:fs";
import { join } from "node:path";
import { ImageResponse } from "next/og";

/* Social share card in the site's palette: the real logo on the sage ground, ink type. */
export const OG_SIZE = { width: 1200, height: 630 };

/** The official full logo (1884 × 512) for share cards. Its embedded metadata is dropped only to keep the card light. */
const svg = readFileSync(join(process.cwd(), "public/brand/taskeni-logo.svg"), "utf8").replace(/<metadata>[\s\S]*?<\/metadata>/, "");
export const LOGO_SRC = `data:image/svg+xml;base64,${Buffer.from(svg).toString("base64")}`;

export function ogImage(title: string, eyebrow = "Taskeni") {
  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", justifyContent: "space-between", padding: 72, background: "#EEF0EE", color: "#1E2120", fontFamily: "sans-serif" }}>
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img src={LOGO_SRC} alt="" width={265} height={72} />
        <div style={{ display: "flex", flexDirection: "column", gap: 18 }}>
          <div style={{ fontSize: 26, textTransform: "uppercase", letterSpacing: 4, color: "#4F5652" }}>{eyebrow}</div>
          <div style={{ fontSize: title.length > 60 ? 60 : 76, lineHeight: 1.05, letterSpacing: -2, maxWidth: 1000 }}>{title}</div>
        </div>
        <div style={{ display: "flex", gap: 12 }}>
          {["#F7E6DE", "#A9D0D4", "#B4D18E", "#F0CDBF"].map((c) => <div key={c} style={{ display: "flex", width: 120, height: 14, borderRadius: 7, background: c }} />)}
        </div>
      </div>
    ),
    OG_SIZE,
  );
}
