import { ImageResponse } from "next/og";

/* Social share card in the site's palette: cream ground, yellow panel, ink type. */
export const OG_SIZE = { width: 1200, height: 630 };

export function ogImage(title: string, eyebrow = "Taskeni") {
  return new ImageResponse(
    (
      <div style={{ width: "100%", height: "100%", display: "flex", flexDirection: "column", justifyContent: "space-between", padding: 72, background: "#FAFAF9", color: "#1B1A14", fontFamily: "sans-serif" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 16 }}>
          <div style={{ display: "flex", width: 56, height: 56, borderRadius: 14, background: "#1B1A14", alignItems: "center", justifyContent: "center" }}>
            <div style={{ display: "flex", width: 26, height: 26, borderRadius: 6, background: "#FBE77C" }} />
          </div>
          <div style={{ fontSize: 36, fontWeight: 600, letterSpacing: -1 }}>Taskeni</div>
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 18 }}>
          <div style={{ fontSize: 26, textTransform: "uppercase", letterSpacing: 4, color: "#5F5F59" }}>{eyebrow}</div>
          <div style={{ fontSize: title.length > 60 ? 60 : 76, lineHeight: 1.05, letterSpacing: -2, maxWidth: 1000 }}>{title}</div>
        </div>
        <div style={{ display: "flex", gap: 12 }}>
          {["#FBE77C", "#AED8DC", "#BEDC8C", "#F2AE9F"].map((c) => <div key={c} style={{ display: "flex", width: 120, height: 14, borderRadius: 7, background: c }} />)}
        </div>
      </div>
    ),
    OG_SIZE,
  );
}
