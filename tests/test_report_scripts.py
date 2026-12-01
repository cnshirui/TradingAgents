"""Shell exports use the configured report directory, not stale project reports."""

from pathlib import Path
import subprocess

import pytest


@pytest.mark.parametrize("script", ["claude.sh", "gemini.sh"])
def test_export_uses_configured_reports_directory(tmp_path, script):
    source = (Path(__file__).resolve().parents[1] / script).read_text()
    publisher = source.split("publish_report() {", 1)[1].split("# run_analysis TICKER", 1)[0]
    reports = tmp_path / "configured-reports"
    run = reports / "NVDA_20261114_125115"
    run.mkdir(parents=True)
    (run / "20261114_NVDA.md").write_text("Current analysis")
    old = tmp_path / "reports" / "NVDA_20260922_000000"
    old.mkdir(parents=True)
    (old / "NVDA_20260922.md").write_text("Stale analysis")
    result = subprocess.run(
        ["bash", "-s", "--", str(reports)],
        input='set -euo pipefail\nREPORTS_DIR="$1"\n'
        + "md_to_pdf() { echo \"PDF: $2\"; }\npublish_report() {"
        + publisher + '\npublish_report NVDA\n',
        text=True, capture_output=True, cwd=tmp_path,
    )
    assert result.returncode == 0, result.stderr
    assert (tmp_path / "20261114_NVDA.md").read_text() == "Current analysis"
    assert "PDF: ./20261114_NVDA.pdf" in result.stdout


@pytest.mark.parametrize("script", ["claude.sh", "gemini.sh"])
def test_export_reports_missing_directory(tmp_path, script):
    source = (Path(__file__).resolve().parents[1] / script).read_text()
    publisher = source.split("publish_report() {", 1)[1].split("# run_analysis TICKER", 1)[0]
    result = subprocess.run(
        ["bash", "-s"], input='set -euo pipefail\nREPORTS_DIR="missing"\n'
        + "publish_report() {" + publisher + '\npublish_report NVDA\n',
        text=True, capture_output=True, cwd=tmp_path,
    )
    assert "no report directory found for NVDA" in result.stderr
