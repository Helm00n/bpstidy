"""Kontrak model data dan sitasi untuk bpstidy."""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

TIDY_COLUMNS: tuple[str, ...] = (
    "domain_code",
    "domain_name",
    "var_id",
    "var_label",
    "vervar",
    "turvar",
    "year",
    "period",
    "value",
    "unit",
    "flag",
)


@dataclass(frozen=True)
class Citation:
    title: str
    source_id: str
    domain_code: str
    domain_name: str
    accessed_date: str
    source_url: str
    bps_attribution: str
    apa7: str
    methodology_note: str = ""
    disclaimer: str = (
        "Data diperoleh melalui wrapper unofficial bpstidy dari Web API resmi BPS "
        "(webapi.bps.go.id). Hak cipta data tetap milik Badan Pusat Statistik."
    )

    def as_rows(self) -> list[tuple[str, str]]:
        rows = [
            ("Judul", self.title),
            ("ID Sumber", self.source_id),
            ("Kode Domain", self.domain_code),
            ("Nama Domain", self.domain_name),
            ("Tanggal Akses", self.accessed_date),
            ("URL Sumber", self.source_url),
            ("Atribusi BPS", self.bps_attribution),
            ("Sitasi APA 7", self.apa7),
        ]
        if self.methodology_note:
            rows.append(("Catatan Metodologi", self.methodology_note))
        rows.append(("Disclaimer", self.disclaimer))
        return rows


@dataclass
class TableResult:
    records: list[dict[str, Any]]
    citation: Citation
    columns: list[str] = field(default_factory=lambda: list(TIDY_COLUMNS))
    table_format: str = "long"
    warnings: list[str] = field(default_factory=list)
    raw_rows: list[list[str]] | None = None

    def to_dicts(self) -> list[dict[str, Any]]:
        return [dict(row) for row in self.records]

    def to_dataframe(self) -> Any:
        try:
            import pandas as pd
        except ImportError as exc:
            raise ImportError(
                "pandas tidak terpasang. Instal dengan `pip install bpstidy[pandas]` "
                "atau gunakan `.to_csv()` / `.to_xlsx()`."
            ) from exc
        return pd.DataFrame(self.records, columns=self.columns)

    def to_csv(self, path: str | Path) -> Path:
        from bpstidy.export import export_csv

        return export_csv(self, Path(path))

    def to_xlsx(self, path: str | Path) -> Path:
        from bpstidy.export import export_xlsx

        return export_xlsx(self, Path(path))
