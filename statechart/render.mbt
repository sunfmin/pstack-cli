///|
/// The Pele release upstream's render reference pins.
pub let pele_version : String = "1.9.0"

///|
/// The script pstack-cli runs to render charts: it imports the caller's
/// Pele from its first argument, renders each `.mmd` after the second (the
/// CSS file) with upstream's limits, puts the CSS first in the root
/// `<svg>` and writes the SVG beside the chart. It answers, as JSON on
/// stdout, each chart's SVG or Pele's error.
pub let render_script : String =
  #|import fs from "node:fs";
  #|import path from "node:path";
  #|import { pathToFileURL } from "node:url";
  #|
  #|const [peleDir, cssFile, ...charts] = process.argv.slice(2);
  #|const { render, PeleError } = await import(
  #|  pathToFileURL(path.join(peleDir, "dist", "pele.js")).href
  #|);
  #|const css = fs.readFileSync(cssFile, "utf8");
  #|const answers = [];
  #|for (const chart of charts) {
  #|  const text = fs.readFileSync(chart, "utf8");
  #|  try {
  #|    const { svg } = render(text, { limit: 1_000_000, outputLimit: 8_000_000, maxEdges: 10_000 });
  #|    const styled = svg.replace(/<svg\b[^>]*>/, (open) => `${open}<style>\n${css}</style>`);
  #|    const out = chart.replace(/\.mmd$/, ".svg");
  #|    fs.writeFileSync(out, styled);
  #|    answers.push({ chart, svg: out });
  #|  } catch (error) {
  #|    if (!(error instanceof PeleError)) throw error;
  #|    answers.push({ chart, error: error.message, mermaid: text });
  #|  }
  #|}
  #|process.stdout.write(JSON.stringify(answers));

///|
/// The `<style>` upstream's `references/render.md` gives for every SVG: its
/// `css` block, light and dark, read from the carried reference.
pub fn render_css() -> String {
  let text = match @catalog.file("skills/statechart/references/render.md") {
    Some(f) => f.text().unwrap_or("")
    None => ""
  }
  guard text.find("```css\n") is Some(start) else { return "" }
  let rest = text[start + 7:].to_owned()
  match rest.find("```") {
    Some(end) => rest[:end].to_owned()
    None => ""
  }
}

///|
/// The SVG a chart renders to: beside it, with the same base name.
pub fn svg_of(chart : String) -> String {
  if chart.has_suffix(".mmd") {
    chart[:chart.length() - 4].to_owned() + ".svg"
  } else {
    chart + ".svg"
  }
}
