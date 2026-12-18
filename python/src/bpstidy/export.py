"""Export TableResult ke CSV (UTF-8) dan Excel (.xlsx) 2 sheet siap olah."""

from __future__ import annotations

import csv
from pathlib import Path
from typing import TYPE_CHECKING, Any

from openpyxl import Workbook
from openpyxl.styles import Font
from openpyxl.utils import get_column_letter

if TYPE_CHECKING:
    from bpstidy.models import TableResult


def _disable_formulas(ws: Any) -> None:
    """Teks dari BPS yang diawali `=` tetap teks, bukan formula Excel (cegah formula injection)."""
    for row in ws.iter_rows():
        for cell in row:
            if cell.data_type == "f":
                cell.data_type = "s"


def export_csv(result: TableResult, path: Path) -> Path:
    """Tulis tabel ke CSV UTF-8 (dengan BOM agar Excel Windows membaca benar); None jadi sel kosong."""
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8-sig", newline="") as fh:
        writer = csv.DictWriter(fh, fieldnames=result.columns, extrasaction="ignore")
        writer.writeheader()
        for row in result.records:
            formatted = {
                col: ("" if row.get(col) is None else row.get(col)) for col in result.columns
            }
            writer.writerow(formatted)
    return path


def export_xlsx(result: TableResult, path: Path) -> Path:
    """Tulis Excel 2 sheet: `Data` (tanpa merged cells) dan `Metadata_Sitasi`."""
    path.parent.mkdir(parents=True, exist_ok=True)
    wb = Workbook()

    ws_data = wb.active
    ws_data.title = "Data"
    ws_data.append(result.columns)
    for col_idx in range(1, len(result.columns) + 1):
        ws_data.cell(row=1, column=col_idx).font = Font(bold=True)

    for row in result.records:
        ws_data.append([row.get(col) for col in result.columns])

    ws_data.freeze_panes = "A2"
    _autofit_columns(ws_data)

    ws_meta = wb.create_sheet(title="Metadata_Sitasi")
    ws_meta.append(["Field", "Value"])
    ws_meta.cell(row=1, column=1).font = Font(bold=True)
    ws_meta.cell(row=1, column=2).font = Font(bold=True)
    for field_name, field_val in result.citation.as_rows():
        ws_meta.append([field_name, field_val])
    if result.warnings:
        ws_meta.append(["Peringatan", "; ".join(result.warnings)])
    _autofit_columns(ws_meta, max_width=90)
    _disable_formulas(ws_data)
    _disable_formulas(ws_meta)

    wb.save(path)
    return path


def _autofit_columns(ws: object, *, max_width: int = 45) -> None:
    for col_cells in ws.columns:
        col_idx = col_cells[0].column
        longest = max((len(str(c.value or "")) for c in col_cells), default=8)
        ws.column_dimensions[get_column_letter(col_idx)].width = min(
            max(longest + 2, 10), max_width
        )
