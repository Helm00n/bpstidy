"""Parser static table HTML BPS (`view/model/statictable`) ke tidy/wide atau raw."""

from __future__ import annotations

import html
import re
from datetime import date
from html.parser import HTMLParser
from typing import Any

from bpstidy.citation import build_citation
from bpstidy.cleaner import MISSING_TOKENS, clean_value, infer_number_locale
from bpstidy.models import TIDY_COLUMNS, TableResult
from bpstidy.parsers.dynamic import pivot_to_wide

_MAX_SPAN = 1000  # cegah ledakan memori dari rowspan/colspan rusak
_YEAR_RE = re.compile(r"\b(19\d{2}|20\d{2})\b")
_FOOTNOTE_PREFIXES = ("keterangan", "catatan", "sumber", "note", "source")


class _HTMLTableExtractor(HTMLParser):
    """Ekstrak tabel HTML pertama menjadi grid 2D dengan proteksi rowspan rusak BPS."""

    def __init__(self) -> None:
        super().__init__()
        self.in_table = False
        self.table_done = False
        self.in_thead = False
        self.in_row = False
        self.in_cell = False
        self.header_row_indices: set[int] = set()
        self.raw_rows: list[list[tuple[str, int, int, bool]]] = []
        self._current_row: list[tuple[str, int, int, bool]] = []
        self._cell_buf: list[str] = []
        self._cell_rowspan = 1
        self._cell_colspan = 1
        self._cell_is_th = False

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        tag = tag.lower()
        if self.table_done:
            return
        if tag == "table" and not self.in_table:
            self.in_table = True
            return
        if not self.in_table:
            return
        if tag == "thead":
            self.in_thead = True
        elif tag == "tr":
            self.in_row = True
            self._current_row = []
        elif tag in {"th", "td"} and self.in_row:
            self.in_cell = True
            self._cell_buf = []
            self._cell_is_th = tag == "th" or self.in_thead
            attr_map = dict(attrs)
            self._cell_rowspan = _safe_span(attr_map.get("rowspan"))
            self._cell_colspan = _safe_span(attr_map.get("colspan"))

    def handle_endtag(self, tag: str) -> None:
        tag = tag.lower()
        if not self.in_table or self.table_done:
            return
        if tag == "table":
            self.in_table = False
            self.table_done = True
        elif tag == "thead":
            self.in_thead = False
        elif tag in {"th", "td"} and self.in_cell:
            text = " ".join(html.unescape("".join(self._cell_buf)).split())
            self._current_row.append(
                (text, self._cell_rowspan, self._cell_colspan, self._cell_is_th)
            )
            self.in_cell = False
        elif tag == "tr" and self.in_row:
            if self._current_row:
                row_idx = len(self.raw_rows)
                if self.in_thead or all(cell[3] for cell in self._current_row):
                    self.header_row_indices.add(row_idx)
                self.raw_rows.append(self._current_row)
            self.in_row = False

    def handle_data(self, data: str) -> None:
        if self.in_cell:
            self._cell_buf.append(data)

    def to_grid(self) -> tuple[list[list[str]], list[list[str]], list[str]]:
        """Kembalikan `(header_rows, body_rows, footnotes)` setelah ekspansi span."""
        grid: list[list[str | None]] = []
        max_width = 0
        for r_idx, row in enumerate(self.raw_rows):
            while len(grid) <= r_idx:
                grid.append([])

            # Proteksi bug export Excel-HTML BPS: jika rowspan membuat total kolom meluap melebihi lebar baris penuh.
            row_span_sum = sum(colspan for _, _, colspan, _ in row)
            existing_filled = sum(1 for cell in grid[r_idx] if cell is not None)
            if (
                existing_filled > 0
                and max_width > 0
                and existing_filled + row_span_sum > max_width
                and row_span_sum >= max_width
            ):
                grid[r_idx] = []

            c_idx = 0
            for text, rowspan, colspan, _ in row:
                while c_idx < len(grid[r_idx]) and grid[r_idx][c_idx] is not None:
                    c_idx += 1
                for dr in range(rowspan):
                    target_r = r_idx + dr
                    while len(grid) <= target_r:
                        grid.append([])
                    while len(grid[target_r]) < c_idx + colspan:
                        grid[target_r].append(None)
                    for dc in range(colspan):
                        grid[target_r][c_idx + dc] = text
                c_idx += colspan
            max_width = max(max_width, len(grid[r_idx]))

        width = max((len(r) for r in grid), default=0)
        normalized = [[(cell or "") for cell in row] + [""] * (width - len(row)) for row in grid]
        if not normalized:
            return [], [], []

        if self.header_row_indices:
            last_header = max(self.header_row_indices)
            return normalized[: last_header + 1], normalized[last_header + 1 :], []

        return _infer_excel_html_sections(normalized)


def _safe_span(raw: str | None) -> int:
    try:
        val = int(raw or 1)
        return min(max(1, val), _MAX_SPAN)
    except ValueError:
        return 1


def _is_value_like(cell: str) -> bool:
    text = cell.strip()
    if not text:
        return False
    if text.lower() in MISSING_TOKENS:
        return True
    val, _ = clean_value(text)
    return val is not None


def _is_banner_row(row: list[str]) -> bool:
    """Deteksi baris judul/subjudul yang bukan header kolom tabel."""
    non_empty = [c.strip() for c in row if c.strip()]
    if not non_empty:
        return True
    unique_texts = set(non_empty)
    return len(unique_texts) == 1 and len(non_empty) <= 2


def _infer_excel_html_sections(
    rows: list[list[str]],
) -> tuple[list[list[str]], list[list[str]], list[str]]:
    """Pisahkan banner judul, header kolom, isi data, dan catatan kaki pada HTML export Excel BPS."""
    first_data_idx = None
    for idx, row in enumerate(rows):
        if not row[0].strip():
            continue
        value_hits = sum(1 for cell in row[1:] if _is_value_like(cell))
        if value_hits >= 2 or (len(row) == 2 and value_hits == 1):
            first_data_idx = idx
            break

    if first_data_idx is None or first_data_idx == 0:
        return rows[:1], rows[1:], []

    candidate_headers = [r for r in rows[:first_data_idx] if not _is_banner_row(r)]
    header_rows = candidate_headers or rows[first_data_idx - 1 : first_data_idx]

    body_rows: list[list[str]] = []
    footnotes: list[str] = []
    in_footnotes = False
    for row in rows[first_data_idx:]:
        first_cell = row[0].strip()
        rest_non_empty = [c.strip() for c in row[1:] if c.strip()]
        if not first_cell and not rest_non_empty:
            continue
        if not rest_non_empty:
            if in_footnotes or first_cell.lower().startswith(_FOOTNOTE_PREFIXES):
                in_footnotes = True
                footnotes.append(first_cell)
            continue
        if in_footnotes:
            footnotes.append(" ".join([first_cell, *rest_non_empty]))
            continue
        body_rows.append(row)

    return header_rows, body_rows, footnotes


def _split_header_parts(header_rows: list[list[str]], col_idx: int) -> tuple[str, str]:
    """Pisahkan kolom header bertingkat menjadi `(turvar, year)`."""
    parts: list[str] = []
    for row in header_rows:
        cell = row[col_idx].strip()
        if cell and (not parts or parts[-1] != cell):
            parts.append(cell)

    if not parts:
        return "", ""

    year = ""
    turvar_parts: list[str] = []
    for part in parts:
        match = _YEAR_RE.search(part)
        if match and part.strip() == match.group(1):
            year = match.group(1)
        else:
            turvar_parts.append(part)

    return " - ".join(turvar_parts), year


def parse_static_table(
    payload: dict[str, Any],
    *,
    domain_code: str,
    domain_name: str = "",
    source_url: str = "https://webapi.bps.go.id/",
    table_format: str = "long",
    raw: bool = False,
    locale: str = "ind",
    accessed_on: date | None = None,
) -> TableResult:
    """Parse payload JSON `view/model/statictable` BPS menjadi tidy/wide atau raw."""
    if table_format not in {"long", "wide"}:
        raise ValueError("table_format harus 'long' atau 'wide'.")

    data = payload.get("data")
    if not isinstance(data, dict):
        raise TypeError("Payload static table tidak memiliki objek 'data'.")

    table_id = str(data.get("table_id", ""))
    title = html.unescape(str(data.get("title", "")).strip())
    updt_date = str(data.get("updt_date", ""))
    year_match = _YEAR_RE.search(updt_date)
    pub_year = year_match.group(1) if year_match else None

    table_html = html.unescape(str(data.get("table", "")))
    extractor = _HTMLTableExtractor()
    extractor.feed(table_html)
    header_rows, body_rows, footnotes = extractor.to_grid()
    all_raw_rows = header_rows + body_rows
    methodology_note = "; ".join(footnotes)

    citation = build_citation(
        title=title,
        source_id=f"static:{table_id}",
        domain_code=str(domain_code),
        domain_name=domain_name,
        source_url=source_url,
        published_year=pub_year,
        methodology_note=methodology_note,
        accessed_on=accessed_on,
    )

    if raw or not header_rows or not body_rows or len(header_rows[0]) < 2:
        warnings: list[str] = []
        if not raw:
            warnings.append(
                "Layout HTML statictable tidak standar; dikembalikan dalam mode fallback raw."
            )
        cols = [f"col_{i + 1}" for i in range(len(all_raw_rows[0]))] if all_raw_rows else []
        raw_records = [dict(zip(cols, row)) for row in all_raw_rows]
        return TableResult(
            records=raw_records,
            citation=citation,
            columns=cols,
            table_format="raw",
            warnings=warnings,
            raw_rows=all_raw_rows,
        )

    n_cols = len(header_rows[0])
    warnings = []
    value_cells = [cell for row in body_rows for cell in row[1:n_cols]]
    table_locale = infer_number_locale(value_cells, default=locale)
    if table_locale != locale:
        warnings.append(
            f"Format angka tabel terdeteksi '{table_locale}' (berbeda dari lang='{locale}'); "
            f"nilai dibaca dengan konvensi '{table_locale}'."
        )
    records: list[dict[str, Any]] = []
    for row in body_rows:
        vervar = row[0].strip()
        if not vervar:
            continue
        if not any(cell.strip() for cell in row[1:n_cols]):
            continue  # baris judul kelompok (mis. "JAWA") tanpa nilai
        for c_idx in range(1, n_cols):
            turvar, year = _split_header_parts(header_rows, c_idx)
            if not turvar and not year and not row[c_idx].strip():
                continue
            clean_val, flag = clean_value(row[c_idx], locale=table_locale)
            records.append(
                {
                    "domain_code": str(domain_code),
                    "domain_name": domain_name,
                    "var_id": f"static:{table_id}",
                    "var_label": title,
                    "vervar": vervar,
                    "turvar": turvar,
                    "year": year,
                    "period": "",
                    "value": clean_val,
                    "unit": "",
                    "flag": flag,
                }
            )

    if table_format == "wide":
        wide_rows, wide_cols = pivot_to_wide(records)
        return TableResult(
            records=wide_rows,
            citation=citation,
            columns=wide_cols,
            table_format="wide",
            warnings=warnings,
            raw_rows=all_raw_rows,
        )

    return TableResult(
        records=records,
        citation=citation,
        columns=list(TIDY_COLUMNS),
        table_format="long",
        warnings=warnings,
        raw_rows=all_raw_rows,
    )
