/** The full logo's artwork, sorted into the parts that move. Path data is untouched. */
export type LogoArt = { tile: { rx: string; fill: string }; stair: string[]; letters: string[][] };

/**
 * The file holds a tile, two stair paths (a fill and its outline), seven letter fills and seven letter
 * outlines. The letters are drawn last to first (i, n, e, k, s, a, T), so they are turned round here.
 */
export function groupArt(svg: string): LogoArt {
  const rect = /<rect\b[^>]*\brx="([^"]+)"[^>]*\bfill="([^"]+)"/.exec(svg);
  const d = [...svg.matchAll(/<path\b[^>]*\bd="([^"]+)"/g)].map((m) => m[1]);
  if (!rect || d.length !== 16) throw new Error("taskeni-logo.svg no longer has a tile, 2 stair paths and 14 letter paths: update src/site/brand/artParse.ts");
  const fills = d.slice(2, 9).reverse();
  const outlines = d.slice(9).reverse();
  return { tile: { rx: rect[1], fill: rect[2] }, stair: d.slice(0, 2), letters: fills.map((f, i) => [f, outlines[i]]) };
}
