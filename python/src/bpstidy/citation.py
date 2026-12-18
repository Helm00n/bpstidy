"""Generator sitasi otomatis untuk sumber data BPS (Atribusi resmi BPS + APA 7)."""

from __future__ import annotations

from datetime import date

from bpstidy.models import Citation

_BULAN_ID: tuple[str, ...] = (
    "",
    "Januari",
    "Februari",
    "Maret",
    "April",
    "Mei",
    "Juni",
    "Juli",
    "Agustus",
    "September",
    "Oktober",
    "November",
    "Desember",
)


def build_citation(
    *,
    title: str,
    source_id: str,
    domain_code: str,
    domain_name: str,
    source_url: str,
    published_year: str | None = None,
    methodology_note: str = "",
    accessed_on: date | None = None,
) -> Citation:
    """Bangun metadata sitasi resmi BPS + format APA 7."""
    access_dt = accessed_on or date.today()
    iso_date = access_dt.isoformat()
    indo_date = f"{access_dt.day} {_BULAN_ID[access_dt.month]} {access_dt.year}"
    # APA 7: tahun terbit tidak diketahui ditulis (t.t.) = tanpa tahun, bukan tahun akses.
    year_str = published_year or "t.t."
    wilayah = f" {domain_name}" if domain_name and domain_name.lower() != "indonesia" else ""
    instansi = f"Badan Pusat Statistik{wilayah}"

    bps_attribution = (
        f'Sumber: {instansi} (BPS), "{title}" (ID: {source_id}, Domain: {domain_code}), '
        f"diakses melalui Web API BPS pada {indo_date}."
    )
    apa7 = f"{instansi}. ({year_str}). {title} [Dataset]. Diakses {indo_date}, dari {source_url}"

    return Citation(
        title=title,
        source_id=source_id,
        domain_code=domain_code,
        domain_name=domain_name,
        accessed_date=iso_date,
        source_url=source_url,
        bps_attribution=bps_attribution,
        apa7=apa7,
        methodology_note=methodology_note,
    )
