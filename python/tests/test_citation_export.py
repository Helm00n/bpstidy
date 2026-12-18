"""Tests untuk sitasi otomatis BPS (APA 7) dan export CSV/XLSX 2 sheet."""

from __future__ import annotations

import csv
import json
from datetime import date
from pathlib import Path

from openpyxl import load_workbook

from bpstidy.parsers.dynamic import parse_dynamic_table

FIXTURES = Path(__file__).resolve().parents[2] / "spec" / "fixtures"


def test_citation_and_xlsx_csv_export(tmp_path: Path) -> None:
    payload = json.loads((FIXTURES / "dynamic_annual.json").read_text(encoding="utf-8"))
    res = parse_dynamic_table(
        payload,
        domain_code="0000",
        domain_name="Indonesia",
        source_url="https://webapi.bps.go.id/v1/api/list/model/data/lang/ind/domain/0000/var/1953",
        accessed_on=date(2026, 12, 18),
    )

    assert "Badan Pusat Statistik" in res.citation.apa7
    assert "18 Desember 2026" in res.citation.apa7
    assert "Sumber: Badan Pusat Statistik" in res.citation.bps_attribution

    csv_path = res.to_csv(tmp_path / "out.csv")
    with csv_path.open("r", encoding="utf-8", newline="") as fh:
        rows = list(csv.DictReader(fh))
    assert len(rows) == 4
    assert rows[3]["value"] == ""
    assert rows[3]["flag"] == "tidak_tersedia"

    xlsx_path = res.to_xlsx(tmp_path / "out.xlsx")
    wb = load_workbook(xlsx_path)
    assert wb.sheetnames == ["Data", "Metadata_Sitasi"]

    ws_data = wb["Data"]
    assert not ws_data.merged_cells.ranges
    assert ws_data["A1"].value == "domain_code"
    assert isinstance(ws_data["I2"].value, float)
    assert ws_data["I2"].value == 4.3
    assert ws_data["I5"].value is None
    assert ws_data["K5"].value == "tidak_tersedia"

    ws_meta = wb["Metadata_Sitasi"]
    meta_dict = {row[0]: row[1] for row in ws_meta.iter_rows(min_row=2, values_only=True)}
    assert "Badan Pusat Statistik" in meta_dict["Sitasi APA 7"]
    assert "unofficial" in meta_dict["Disclaimer"].lower()


def test_xlsx_text_starting_with_equals_is_not_formula(tmp_path: Path) -> None:
    from bpstidy.citation import build_citation
    from bpstidy.models import TableResult

    cit = build_citation(
        title='=HYPERLINK("x")',
        source_id="1",
        domain_code="0000",
        domain_name="Indonesia",
        source_url="https://webapi.bps.go.id/",
    )
    res = TableResult(
        records=[{"vervar": "=1+1", "value": 2.0}], citation=cit, columns=["vervar", "value"]
    )
    out = res.to_xlsx(tmp_path / "x.xlsx")
    wb = load_workbook(out)
    assert wb["Data"]["A2"].data_type == "s"
    assert wb["Data"]["A2"].value == "=1+1"
    assert wb["Metadata_Sitasi"]["B2"].data_type == "s"
