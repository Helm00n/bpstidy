"""CLI ringan bpstidy untuk pengguna SDK, Excel, SPSS, dan Minitab."""

from __future__ import annotations

import argparse
import sys
from collections.abc import Sequence
from pathlib import Path

from bpstidy.client import BPSAPIError, BPSAuthError, BPSClient
from bpstidy.models import TableResult


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="bpstidy",
        description="CLI unofficial untuk mengunduh data BPS ke CSV/Excel rapi + sitasi otomatis.",
    )
    parser.add_argument("--api-key", default=None, help="Opsional; default baca env BPS_API_KEY")
    parser.add_argument("--lang", default="ind", choices=["ind", "eng"])
    parser.add_argument("--no-cache", action="store_true", help="Abaikan local disk cache")

    sub = parser.add_subparsers(dest="command", required=True)

    p_dom = sub.add_parser("domains", help="Cari kode domain wilayah BPS")
    p_dom.add_argument("--type", dest="domain_type", default="all", choices=["all", "prov", "kab"])
    p_dom.add_argument("--query", default=None, help="Filter nama/kode wilayah")

    p_search = sub.add_parser("search", help="Cari variabel statistik BPS")
    p_search.add_argument("keyword", help="Kata kunci pencarian variabel")
    p_search.add_argument("--domain", default="0000", help="Kode domain BPS (default: 0000)")
    p_search.add_argument("--max-pages", type=int, default=3)

    p_years = sub.add_parser("years", help="Lihat daftar tahun (`th_id`) tersedia untuk variabel")
    p_years.add_argument("--domain", required=True, help="Kode domain BPS")
    p_years.add_argument("--var", dest="var_id", required=True, help="ID variabel BPS")

    p_fetch = sub.add_parser("fetch", help="Unduh dynamic table BPS ke .xlsx atau .csv")
    p_fetch.add_argument("--domain", required=True, help="Kode domain BPS (mis. 0000, 3500)")
    p_fetch.add_argument("--var", dest="var_id", required=True, help="ID variabel BPS")
    p_fetch.add_argument(
        "--th", default=None, help="Opsional kode th_id BPS (mis. 124 atau 123:125)"
    )
    p_fetch.add_argument(
        "--years",
        default=None,
        help="Opsional tahun kalender (mis. 2024, 2022:2024, atau 2022,2024); kosong = semua tahun",
    )
    p_fetch.add_argument("--format", dest="table_format", default="long", choices=["long", "wide"])
    p_fetch.add_argument("--out", required=True, help="Path file output (.xlsx atau .csv)")

    p_static = sub.add_parser("static", help="Unduh static table HTML BPS ke .xlsx atau .csv")
    p_static.add_argument("--domain", required=True, help="Kode domain BPS")
    p_static.add_argument("--id", dest="table_id", required=True, help="ID static table BPS")
    p_static.add_argument("--format", dest="table_format", default="long", choices=["long", "wide"])
    p_static.add_argument("--raw", action="store_true", help="Export tabel mentah tanpa tidy")
    p_static.add_argument("--out", required=True, help="Path file output (.xlsx atau .csv)")

    return parser


def _write_output(result: TableResult, out_path: str) -> Path:
    target = Path(out_path)
    ext = target.suffix.lower()
    if ext == ".csv":
        return result.to_csv(target)
    if ext == ".xlsx":
        return result.to_xlsx(target)
    raise ValueError("Ekstensi --out harus .xlsx atau .csv")


def run_cli(argv: Sequence[str] | None = None, *, client: BPSClient | None = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)

    owns_client = client is None
    try:
        active_client = client or BPSClient(
            api_key=args.api_key,
            lang=args.lang,
            use_cache=not args.no_cache,
        )
    except (BPSAuthError, ValueError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 2

    try:
        if args.command == "domains":
            rows = active_client.list_domains(domain_type=args.domain_type, query=args.query)
            for row in rows:
                print(f"{row.get('domain_id', '')}\t{row.get('domain_name', '')}")
            return 0

        if args.command == "search":
            rows = active_client.list_variables(
                domain=args.domain,
                keyword=args.keyword,
                max_pages=args.max_pages,
            )
            for row in rows:
                unit = row.get("unit")
                unit_suffix = f"\t({unit})" if unit else ""
                print(f"{row.get('var_id', '')}\t{row.get('title', '')}{unit_suffix}")
            return 0

        if args.command == "years":
            rows = active_client.list_years(domain=args.domain, var_id=args.var_id)
            for row in rows:
                label = row.get("th") or row.get("tahun") or ""
                print(f"{row.get('th_id', '')}\t{label}")
            return 0

        if args.command == "fetch":
            res = active_client.get_dynamic_table(
                domain=args.domain,
                var_id=args.var_id,
                th=args.th,
                years=args.years,
                table_format=args.table_format,
            )
            saved = _write_output(res, args.out)
            print(f"Tersimpan {len(res.records)} baris ke {saved}")
            print(f"Sitasi (APA 7): {res.citation.apa7}")
            return 0

        if args.command == "static":
            res = active_client.get_static_table(
                domain=args.domain,
                table_id=args.table_id,
                table_format=args.table_format,
                raw=args.raw,
            )
            saved = _write_output(res, args.out)
            print(f"Tersimpan {len(res.records)} baris ke {saved}")
            for warn in res.warnings:
                print(f"Peringatan: {warn}", file=sys.stderr)
            print(f"Sitasi (APA 7): {res.citation.apa7}")
            return 0

        return 1
    except (BPSAPIError, ValueError, TypeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except OSError as exc:
        print(
            f"Error: gagal menulis file ({exc}). Pastikan file tidak sedang dibuka di Excel "
            "dan folder tujuan bisa ditulis.",
            file=sys.stderr,
        )
        return 1
    finally:
        if owns_client:
            active_client.close()


def main() -> None:
    raise SystemExit(run_cli())
