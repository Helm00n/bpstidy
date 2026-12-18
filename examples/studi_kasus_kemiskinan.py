"""Contoh studi kasus akademik: panel data Garis Kemiskinan & P1 BPS siap olah Excel/SPSS/Minitab."""

from __future__ import annotations

from pathlib import Path

from bpstidy import BPSClient


def main() -> None:
    out_dir = Path("output_studi_kasus")
    out_dir.mkdir(exist_ok=True)

    # Membaca BPS_API_KEY dari environment variable (jangan hardcode token)
    with BPSClient(lang="ind") as client:
        # 1. Tarik Garis Kemiskinan (var 195) format long/panel (siap olah regresi panel / SPSS / R)
        gk = client.get_dynamic_table(
            domain="0000",
            var_id=195,
            years="2023:2025",
            table_format="long",
        )
        gk.to_xlsx(out_dir / "panel_garis_kemiskinan_2023_2025.xlsx")
        gk.to_csv(out_dir / "panel_garis_kemiskinan_2023_2025.csv")

        # 2. Tarik Indeks Kedalaman Kemiskinan P1 (var 503) format wide (siap tabel deskriptif Excel)
        p1 = client.get_dynamic_table(
            domain="0000",
            var_id=503,
            years="2023:2025",
            table_format="wide",
        )
        p1.to_xlsx(out_dir / "tabel_silang_p1_2023_2025.xlsx")

        print(
            f"Selesai. Baris Garis Kemiskinan: {len(gk.records)} | Baris P1 wide: {len(p1.records)}"
        )
        print("\nSitasi APA 7 otomatis:")
        print("-", gk.citation.apa7)
        print("-", p1.citation.apa7)
        if gk.citation.methodology_note:
            print("\nCatatan Metodologi BPS:", gk.citation.methodology_note)


if __name__ == "__main__":
    main()
