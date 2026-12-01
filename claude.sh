#!/usr/bin/env bash
# Run a TradingAgents analysis with Claude, or convert a report to PDF.
#
#   ./claude.sh AMD                 # analyze one ticker
#   ./claude.sh AMD NVDA MU         # several, run one after another
#   ./claude.sh 20261123_MUU.md     # only convert an existing report to PDF
#
# Each analysis is saved to the project root as <YYYYMMDD>_<TICKER>.md, with a
# PDF rendered next to it. Settings live below; only the symbol changes per run.
set -euo pipefail

# ---- analysis settings (edit here) ------------------------------------------
MODEL="anthropic/claude-fable-5-2"
REASONING="high"                  # none … max
LANG_OUT="简体中文"                # report language
TIME_LIMIT="30m"                  # per ticker
# -----------------------------------------------------------------------------

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

cd "$(dirname "$0")"

if [ $# -eq 0 ]; then
  echo "usage: $0 TICKER|REPORT.md [...]" >&2
  exit 1
fi

# The CLI reads keys from the environment, not from .env. Export only the
# keys that have a value: an empty one would shadow a key stored with
# `tradingagents key <provider>`.
if [ -f .env ]; then
  while IFS='=' read -r key value; do
    [ -n "$value" ] && export "$key=$value"
  done < <(grep -E '^[A-Za-z_][A-Za-z0-9_]*=' .env)
fi

# md_to_pdf FILE.md OUT.pdf
# pandoc turns the markdown into HTML; headless Chrome prints it to PDF.
# The body font is STHeiti on purpose: Chrome cannot embed PingFang SC as a
# real font subset and draws every glyph as a Type3 outline instead, which
# doubles the file size. STHeiti embeds as a normal subset.
md_to_pdf() {
  local md="$1" pdf="$2" base html css
  if [ ! -f "$md" ]; then
    echo "!! not found: $md" >&2
    return 1
  fi
  if ! command -v pandoc >/dev/null || [ ! -x "$CHROME" ]; then
    echo "!! pandoc or Google Chrome missing; cannot make PDF" >&2
    return 1
  fi
  base="$(basename "$md" .md)"
  html="$(mktemp -t "$base.XXXXXX").html"
  css="${html%.html}.css"
  cat > "$css" <<'CSS'
body { font-family: "STHeiti", "Songti SC", "Helvetica Neue", Arial, sans-serif; font-size: 11pt; line-height: 1.5; max-width: 900px; margin: 0 auto; padding: 24px; color: #222; }
h1 { font-size: 20pt; border-bottom: 2px solid #444; padding-bottom: 4px; }
h2 { font-size: 16pt; margin-top: 1.6em; border-bottom: 1px solid #999; }
h3 { font-size: 13pt; margin-top: 1.2em; }
table { border-collapse: collapse; width: 100%; margin: 0.8em 0; font-size: 10pt; }
th, td { border: 1px solid #bbb; padding: 4px 8px; text-align: left; vertical-align: top; }
th { background: #eee; }
code { font-family: Menlo, monospace; font-size: 9.5pt; background: #f4f4f4; padding: 0 3px; }
pre { background: #f4f4f4; padding: 8px; overflow-x: auto; white-space: pre-wrap; }
hr { border: 0; border-top: 1px solid #ccc; margin: 1.2em 0; }
blockquote { border-left: 3px solid #ccc; margin: 0; padding-left: 12px; color: #555; }
@page { size: A4; margin: 18mm 15mm; }
CSS
  pandoc -s -f gfm -t html5 --metadata title="$base" -c "$css" "$md" -o "$html"
  "$CHROME" --headless=new --disable-gpu --no-pdf-header-footer \
    --print-to-pdf="$(cd "$(dirname "$pdf")" && pwd)/$(basename "$pdf")" \
    "file://$html" >/dev/null 2>&1 || true
  rm -f "$html" "$css"
  if [ -s "$pdf" ]; then
    echo "Complete report: $pdf"
  else
    echo "!! PDF export failed for $md" >&2
    return 1
  fi
}

# run_analysis TICKER
# Exit code 3 means a limit was reached and the answer may be partial; it is
# still kept. Any other failure leaves no report behind.
run_analysis() {
  local ticker="$1" out status=0
  out="$(date +%Y%m%d)_$ticker.md"
  echo "==> $ticker"
  if [ ! -f dist/cli/main.js ]; then
    npm ci --ignore-scripts && npm run build
  fi
  node dist/cli/main.js --model "$MODEL" --reasoning "$REASONING" \
    --limit "question.time=$TIME_LIMIT" \
    -p "Use the full-analysis skill for $ticker as of today. Write the whole report in $LANG_OUT, in Markdown, ending with a clear rating and the reasons for it." \
    > "$out" || status=$?
  if [ "$status" -ne 0 ] && [ "$status" -ne 3 ]; then
    rm -f "$out"
    echo "!! analysis failed for $ticker (exit $status)" >&2
    return
  fi
  [ "$status" -eq 3 ] && echo "!! $ticker stopped at a limit; the report may be partial" >&2
  echo "Complete report: $out"
  md_to_pdf "$out" "${out%.md}.pdf" || true
}

for arg in "$@"; do
  case "$arg" in
    *.md) md_to_pdf "$arg" "${arg%.md}.pdf" ;;
    *)    run_analysis "$(echo "$arg" | tr '[:lower:]' '[:upper:]')" ;;
  esac
done
