"""Parser dynamic table BPS (`model/data`) ke format long/tidy dan wide."""

from __future__ import annotations

import html
import re
from datetime import date
from typing import Any

from bpstidy.citation import build_citation
from bpstidy.cleaner import clean_value
from bpstidy.models import TIDY_COLUMNS, TableResult

_HTML_TAG_RE = re.compile(r"<[^>]+>")


def _clean_label(value: Any) -> str:
    text = html.unescape(str(value or ""))
    text = _HTML_TAG_RE.sub("", text)
    return " ".join(text.split())


def _extract_year_from_timestamp(ts: str | None) -> str | None:
    if not ts:
        return None
    match = re.search(r"(20\d{2}|19\d{2})", str(ts))
    return match.group(1) if match else None


def pivot_to_wide(records: list[dict[str, Any]]) -> tuple[list[dict[str, Any]], list[str]]:
    """Ubah tidy records menjadi tabel silang (wide) berdasarkan kolom year/period."""
    index_cols = ["domain_code", "domain_name", "var_id", "var_label", "vervar", "turvar", "unit"]
    grouped: dict[tuple[Any, ...], dict[str, Any]] = {}
    value_cols: list[str] = []

    for row in records:
        key = tuple(row.get(c, "") for c in index_cols)
        if key not in grouped:
            grouped[key] = {c: row.get(c, "") for c in index_cols}
        period = str(row.get("period", "") or "").strip()
        year = str(row.get("year", "") or "").strip()
        col_name = f"{year}_{period}" if period and period.lower() != "tahun" else year
        col_name = col_name or "value"
        if col_name not in value_cols:
            value_cols.append(col_name)
        grouped[key][col_name] = row.get("value")

    columns = index_cols + value_cols
    wide_rows = [{col: entry.get(col) for col in columns} for entry in grouped.values()]
    return wide_rows, columns


def parse_dynamic_table(
    payload: dict[str, Any],
    *,
    domain_code: str,
    domain_name: str = "",
    source_url: str = "https://webapi.bps.go.id/",
    table_format: str = "long",
    locale: str = "ind",
    accessed_on: date | None = None,
) -> TableResult:
    """Parse payload JSON `list/model/data` BPS ke TableResult (long/wide)."""
    if table_format not in {"long", "wide"}:
        raise ValueError("table_format harus 'long' atau 'wide'.")

    var_list = payload.get("var") or []
    vervar_list = payload.get("vervar") or []
    turvar_list = payload.get("turvar") or [{"val": 0, "label": "Tidak Ada"}]
    tahun_list = payload.get("tahun") or []
    turtahun_list = payload.get("turtahun") or [{"val": 0, "label": "Tahun"}]
    datacontent = payload.get("datacontent") or {}

    if not var_list:
        raise ValueError("Payload dynamic table tidak memiliki metadata 'var'.")

    primary_var = var_list[0]
    title = _clean_label(primary_var.get("label", ""))
    primary_var_id = str(primary_var.get("val", ""))
    methodology_note = _clean_label(primary_var.get("note", ""))
    pub_year = _extract_year_from_timestamp(payload.get("last_update"))

    records: list[dict[str, Any]] = []
    for var_item in var_list:
        var_val = str(var_item.get("val", ""))
        var_label = _clean_label(var_item.get("label", ""))
        unit = _clean_label(var_item.get("unit", ""))

        for ver_item in vervar_list:
            ver_val = str(ver_item.get("val", ""))
            ver_label = _clean_label(ver_item.get("label", ""))

            for tur_item in turvar_list:
                tur_val = str(tur_item.get("val", ""))
                tur_label = _clean_label(tur_item.get("label", ""))
                if tur_label.lower() in {"tidak ada", "none"}:
                    tur_label = ""

                for th_item in tahun_list:
                    th_val = str(th_item.get("val", ""))
                    th_label = _clean_label(th_item.get("label", ""))

                    for tt_item in turtahun_list:
                        tt_val = str(tt_item.get("val", ""))
                        tt_label = _clean_label(tt_item.get("label", ""))

                        composite_key = f"{ver_val}{var_val}{tur_val}{th_val}{tt_val}"
                        if composite_key not in datacontent:
                            continue

                        clean_val, flag = clean_value(datacontent[composite_key], locale=locale)
                        records.append(
                            {
                                "domain_code": str(domain_code),
                                "domain_name": domain_name,
                                "var_id": var_val,
                                "var_label": var_label,
                                "vervar": ver_label,
                                "turvar": tur_label,
                                "year": th_label,
                                "period": tt_label,
                                "value": clean_val,
                                "unit": unit,
                                "flag": flag,
                            }
                        )

    warnings: list[str] = []
    if not records:
        warnings.append("Tidak ada nilai yang cocok dengan kombinasi vervar/tahun yang diminta.")
    elif len(records) < len(datacontent):
        warnings.append(
            f"{len(datacontent) - len(records)} nilai di datacontent tidak terpetakan ke "
            "metadata vervar/turvar/tahun; cek apakah format respons BPS berubah."
        )

    citation = build_citation(
        title=title,
        source_id=primary_var_id,
        domain_code=str(domain_code),
        domain_name=domain_name,
        source_url=source_url,
        published_year=pub_year,
        methodology_note=methodology_note,
        accessed_on=accessed_on,
    )

    if table_format == "wide":
        wide_rows, wide_cols = pivot_to_wide(records)
        return TableResult(
            records=wide_rows,
            citation=citation,
            columns=wide_cols,
            table_format="wide",
            warnings=warnings,
        )

    return TableResult(
        records=records,
        citation=citation,
        columns=list(TIDY_COLUMNS),
        table_format="long",
        warnings=warnings,
    )
