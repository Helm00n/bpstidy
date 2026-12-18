"""Golden-fixture tests untuk parser dynamic dan static table (kontrak lintas bahasa)."""

from __future__ import annotations

import csv
import json
from datetime import date
from pathlib import Path

from bpstidy.parsers.dynamic import parse_dynamic_table
from bpstidy.parsers.static import parse_static_table

FIXTURES = Path(__file__).resolve().parents[2] / "spec" / "fixtures"


def _read_expected_csv(name: str) -> list[dict[str, str]]:
    with (FIXTURES / name).open("r", encoding="utf-8", newline="") as fh:
        return list(csv.DictReader(fh))


def _serialize_records(records: list[dict]) -> list[dict[str, str]]:
    out = []
    for row in records:
        out.append({k: ("" if v is None else str(v)) for k, v in row.items()})
    return out


def test_dynamic_annual_matches_golden_fixture() -> None:
    payload = json.loads((FIXTURES / "dynamic_annual.json").read_text(encoding="utf-8"))
    res = parse_dynamic_table(
        payload,
        domain_code="0000",
        domain_name="Indonesia",
        accessed_on=date(2026, 12, 18),
    )
    assert _serialize_records(res.records) == _read_expected_csv("dynamic_annual_expected.csv")


def test_dynamic_monthly_flags_matches_golden_fixture() -> None:
    payload = json.loads((FIXTURES / "dynamic_monthly_flags.json").read_text(encoding="utf-8"))
    res = parse_dynamic_table(
        payload,
        domain_code="3500",
        domain_name="Jawa Timur",
        accessed_on=date(2026, 12, 18),
    )
    assert _serialize_records(res.records) == _read_expected_csv(
        "dynamic_monthly_flags_expected.csv"
    )


def test_dynamic_wide_format() -> None:
    payload = json.loads((FIXTURES / "dynamic_annual.json").read_text(encoding="utf-8"))
    res = parse_dynamic_table(
        payload, domain_code="0000", domain_name="Indonesia", table_format="wide"
    )
    assert res.table_format == "wide"
    assert "2024" in res.columns and "2025" in res.columns
    assert len(res.records) == 2
    jakarta = next(r for r in res.records if r["vervar"] == "DKI Jakarta")
    assert jakarta["2024"] == 4.3
    assert jakarta["2025"] == 4.15


def test_static_html_table_matches_golden_fixture() -> None:
    payload = json.loads((FIXTURES / "static_html_table.json").read_text(encoding="utf-8"))
    res = parse_static_table(
        payload,
        domain_code="0000",
        domain_name="Indonesia",
        accessed_on=date(2026, 12, 18),
    )
    assert _serialize_records(res.records) == _read_expected_csv("static_html_table_expected.csv")


def test_static_table_raw_fallback_on_nonstandard_html() -> None:
    payload = {
        "status": "OK",
        "data": {
            "table_id": 9999,
            "title": "Tabel Anomali",
            "updt_date": "2025-01-01",
            "table": "<div>Tidak ada tag table HTML</div>",
        },
    }
    res = parse_static_table(payload, domain_code="0000", domain_name="Indonesia")
    assert res.table_format == "raw"
    assert res.warnings


def test_verified_live_recorded_fixtures_match_golden_csv() -> None:
    recorded = FIXTURES / "recorded"
    if not (recorded / "dynamic_0000_195.json").exists():
        return

    for name in ("dynamic_0000_195", "dynamic_0000_503"):
        payload = json.loads((recorded / f"{name}.json").read_text(encoding="utf-8"))
        res = parse_dynamic_table(
            payload,
            domain_code="0000",
            domain_name="Indonesia",
            accessed_on=date(2026, 12, 18),
        )
        assert len(res.records) == len(payload["datacontent"])
        assert _serialize_records(res.records) == _read_expected_csv(
            f"recorded/{name}_expected.csv"
        )

    static_payload = json.loads((recorded / "static_0000_2264.json").read_text(encoding="utf-8"))
    sres = parse_static_table(
        static_payload,
        domain_code="0000",
        domain_name="Indonesia",
        accessed_on=date(2026, 12, 18),
    )
    assert len(sres.records) == 60
    assert "Opening stock = stock 2019" in sres.citation.methodology_note
    assert _serialize_records(sres.records) == _read_expected_csv(
        "recorded/static_0000_2264_expected.csv"
    )


def _static_payload(table_html: str, updt_date: str = "") -> dict:
    return {
        "status": "OK",
        "data": {"table_id": 9, "title": "Uji", "updt_date": updt_date, "table": table_html},
    }


def test_static_skips_group_rows_and_infers_decimal_dot() -> None:
    html_table = (
        "<table><tr><th>Wilayah</th><th>2023</th><th>2024</th></tr>"
        "<tr><td>JAWA</td><td></td><td></td></tr>"
        "<tr><td>Jawa Barat</td><td>4.15</td><td>12.345</td></tr></table>"
    )
    res = parse_static_table(_static_payload(html_table), domain_code="0000", locale="ind")
    assert [r["vervar"] for r in res.records] == ["Jawa Barat", "Jawa Barat"]
    assert [r["value"] for r in res.records] == [4.15, 12.345]
    assert any("eng" in w for w in res.warnings)


def test_citation_without_publication_year_uses_tt() -> None:
    html_table = (
        "<table><tr><th>Wilayah</th><th>2024</th></tr><tr><td>A</td><td>1</td></tr></table>"
    )
    res = parse_static_table(
        _static_payload(html_table), domain_code="0000", accessed_on=date(2026, 1, 2)
    )
    assert "(t.t.)" in res.citation.apa7


def test_dynamic_warns_when_datacontent_unmapped() -> None:
    payload = json.loads((FIXTURES / "dynamic_annual.json").read_text(encoding="utf-8"))
    payload["datacontent"]["999999999"] = 1.0
    res = parse_dynamic_table(payload, domain_code="0000")
    assert any("tidak terpetakan" in w for w in res.warnings)
