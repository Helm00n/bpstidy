"""Rekam respons JSON asli Web API BPS ke spec/fixtures/recorded/ dengan sensor API Key otomatis."""

from __future__ import annotations

import argparse
import json
import os
import re
from pathlib import Path

import httpx

BASE_URL = "https://webapi.bps.go.id/v1/api"
KEY_PATTERN = re.compile(r"(/key/)([^/?#]+)")


def sanitize_text(text: str, api_key: str) -> str:
    cleaned = KEY_PATTERN.sub(r"\1REDACTED", text)
    if api_key:
        cleaned = cleaned.replace(api_key, "REDACTED")
    return cleaned


def fetch_and_save(client: httpx.Client, url: str, out_path: Path, api_key: str) -> None:
    resp = client.get(url, timeout=30.0)
    if resp.status_code >= 400:
        detail = sanitize_text(resp.text[:300], api_key)
        raise SystemExit(
            f"Error HTTP {resp.status_code} di {sanitize_text(url, api_key)}: {detail}"
        )
    raw = sanitize_text(resp.text, api_key)
    payload = json.loads(raw)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Tersimpan: {out_path}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Rekam golden fixtures asli BPS (tanpa API Key).")
    parser.add_argument("--domain", default="0000", help="Kode domain BPS (default: 0000)")
    parser.add_argument(
        "--var", dest="var_id", type=int, required=True, help="ID variabel dynamic table"
    )
    parser.add_argument("--th", default="", help="Opsional filter ID tahun BPS (mis. 124)")
    parser.add_argument("--static-id", type=int, default=None, help="Opsional ID static table")
    parser.add_argument("--lang", default="ind", choices=["ind", "eng"])
    parser.add_argument("--out-dir", default="spec/fixtures/recorded")
    args = parser.parse_args()

    api_key = os.getenv("BPS_API_KEY", "").strip()
    if not api_key:
        raise SystemExit("Error: Set environment variable BPS_API_KEY terlebih dahulu.")

    out_dir = Path(args.out_dir)

    with httpx.Client() as client:
        years_url = (
            f"{BASE_URL}/list/model/th/lang/{args.lang}/domain/{args.domain}"
            f"/var/{args.var_id}/key/{api_key}/"
        )
        years_path = out_dir / f"years_{args.domain}_{args.var_id}.json"
        fetch_and_save(client, years_url, years_path, api_key)

        th_value = args.th.strip()
        if not th_value:
            years_payload = json.loads(years_path.read_text(encoding="utf-8"))
            data_block = years_payload.get("data")
            year_items = (
                data_block[1] if isinstance(data_block, list) and len(data_block) >= 2 else []
            )
            picked = [str(item["th_id"]) for item in year_items[:3] if "th_id" in item]
            if not picked:
                raise SystemExit("Error: Tidak ada th_id tersedia untuk variabel ini.")
            th_value = ";".join(picked)

        targets: dict[str, str] = {
            "domains.json": f"{BASE_URL}/domain/type/all/key/{api_key}/",
            "subjects.json": f"{BASE_URL}/list/model/subject/lang/{args.lang}/domain/{args.domain}/key/{api_key}/",
            "variables.json": f"{BASE_URL}/list/model/var/lang/{args.lang}/domain/{args.domain}/key/{api_key}/",
            f"dynamic_{args.domain}_{args.var_id}.json": (
                f"{BASE_URL}/list/model/data/lang/{args.lang}/domain/{args.domain}"
                f"/var/{args.var_id}/th/{th_value}/key/{api_key}/"
            ),
        }
        if args.static_id is not None:
            targets[f"static_{args.domain}_{args.static_id}.json"] = (
                f"{BASE_URL}/view/model/statictable/lang/{args.lang}/domain/{args.domain}"
                f"/id/{args.static_id}/key/{api_key}/"
            )

        for filename, url in targets.items():
            fetch_and_save(client, url, out_dir / filename, api_key)


if __name__ == "__main__":
    main()
