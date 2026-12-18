"""Smoke tests untuk CLI bpstidy."""

from __future__ import annotations

import json
from pathlib import Path

import httpx
from openpyxl import load_workbook

from bpstidy.cli import run_cli
from bpstidy.client import BPSClient

FIXTURES = Path(__file__).resolve().parents[2] / "spec" / "fixtures"


def _mock_client(tmp_path: Path) -> BPSClient:
    def handler(request: httpx.Request) -> httpx.Response:
        url = str(request.url)
        if "/domain/type/" in url:
            return httpx.Response(
                200, json=json.loads((FIXTURES / "domains.json").read_text("utf-8"))
            )
        if "/model/var/" in url:
            return httpx.Response(
                200, json=json.loads((FIXTURES / "variables.json").read_text("utf-8"))
            )
        if "/model/th/" in url:
            return httpx.Response(
                200,
                json={
                    "status": "OK",
                    "data-availability": "available",
                    "data": [
                        {"page": 1, "pages": 1, "total": 2},
                        [{"th_id": 124, "th": "2024"}, {"th_id": 125, "th": "2025"}],
                    ],
                },
            )
        if "/model/data/" in url and "/th/" in url:
            return httpx.Response(
                200, json=json.loads((FIXTURES / "dynamic_annual.json").read_text("utf-8"))
            )
        if "/model/statictable/" in url:
            return httpx.Response(
                200, json=json.loads((FIXTURES / "static_html_table.json").read_text("utf-8"))
            )
        return httpx.Response(404, json={"status": "Error"})

    return BPSClient(
        api_key="dummy_key",
        rate_limit_per_sec=0,
        cache_dir=tmp_path / "cache",
        http_client=httpx.Client(transport=httpx.MockTransport(handler)),
    )


def test_cli_domains_search_fetch_static(tmp_path: Path, capsys: object) -> None:
    client = _mock_client(tmp_path)

    assert run_cli(["domains", "--query", "Jawa Timur"], client=client) == 0
    out = capsys.readouterr().out
    assert "3500\tJawa Timur" in out

    assert run_cli(["search", "miskin", "--domain", "0000"], client=client) == 0
    out = capsys.readouterr().out
    assert "1953" in out

    xlsx_out = tmp_path / "kemiskinan.xlsx"
    assert (
        run_cli(
            [
                "fetch",
                "--domain",
                "0000",
                "--var",
                "1953",
                "--format",
                "long",
                "--out",
                str(xlsx_out),
            ],
            client=client,
        )
        == 0
    )
    assert xlsx_out.exists()
    wb = load_workbook(xlsx_out)
    assert wb.sheetnames == ["Data", "Metadata_Sitasi"]

    csv_out = tmp_path / "statis.csv"
    assert (
        run_cli(
            ["static", "--domain", "0000", "--id", "1491", "--out", str(csv_out)],
            client=client,
        )
        == 0
    )
    assert csv_out.exists()
    assert "10684.9" in csv_out.read_text(encoding="utf-8")
