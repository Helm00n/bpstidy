"""HTTP client tahan banting untuk Web API BPS v1."""

from __future__ import annotations

import os
import re
import time
from pathlib import Path
from typing import Any
from urllib.parse import quote

import httpx

from bpstidy.cache import DiskCache
from bpstidy.models import TableResult

BASE_URL = "https://webapi.bps.go.id/v1/api"
_KEY_SEGMENT_RE = re.compile(r"(/key/)([^/?#]+)")
_RETRYABLE_STATUS = {429, 500, 502, 503, 504}


class BPSAuthError(ValueError):
    """Raised saat BPS_API_KEY tidak tersedia atau kosong."""


class BPSAPIError(RuntimeError):
    """Raised saat request/respons Web API BPS gagal (API Key selalu disensor)."""


def mask_secret(text: str, api_key: str) -> str:
    """Sensor token API dari log, cache key, atau pesan error."""
    masked = _KEY_SEGMENT_RE.sub(r"\1REDACTED", text)
    if api_key:
        masked = masked.replace(api_key, "REDACTED")
    return masked


class BPSClient:
    """Client sinkron untuk 5 endpoint inti Web API BPS."""

    def __init__(
        self,
        api_key: str | None = None,
        *,
        lang: str = "ind",
        rate_limit_per_sec: float = 2.0,
        max_retries: int = 3,
        backoff_base: float = 0.5,
        timeout: float = 30.0,
        cache_dir: str | Path | None = None,
        cache_ttl: int = 86_400,
        use_cache: bool = True,
        http_client: httpx.Client | None = None,
    ) -> None:
        resolved_key = (api_key if api_key is not None else os.getenv("BPS_API_KEY", "")).strip()
        if not resolved_key:
            raise BPSAuthError(
                "BPS_API_KEY tidak ditemukan. Daftar di https://webapi.bps.go.id/developer/ "
                "lalu set environment variable BPS_API_KEY atau kirim parameter api_key."
            )
        if lang not in {"ind", "eng"}:
            raise ValueError("lang harus 'ind' atau 'eng'.")

        self._api_key = resolved_key
        self.lang = lang
        self.rate_limit_per_sec = rate_limit_per_sec
        self.max_retries = max_retries
        self.backoff_base = backoff_base
        self.timeout = timeout
        self.use_cache = use_cache
        self._last_request_ts = 0.0
        self._owns_client = http_client is None
        self._client = http_client or httpx.Client(timeout=timeout)

        default_cache = Path.home() / ".cache" / "bpstidy"
        self._cache = DiskCache(Path(cache_dir) if cache_dir else default_cache, ttl_seconds=cache_ttl)

    def close(self) -> None:
        if self._owns_client:
            self._client.close()

    def __enter__(self) -> BPSClient:
        return self

    def __exit__(self, *_: object) -> None:
        self.close()

    def _throttle(self) -> None:
        if self.rate_limit_per_sec <= 0:
            return
        min_interval = 1.0 / self.rate_limit_per_sec
        elapsed = time.monotonic() - self._last_request_ts
        if elapsed < min_interval:
            time.sleep(min_interval - elapsed)

    def _request_json(self, path_without_key: str, *, use_cache: bool | None = None) -> dict[str, Any]:
        cache_enabled = self.use_cache if use_cache is None else use_cache
        clean_path = path_without_key.strip("/")
        cache_key = f"{BASE_URL}/{clean_path}"

        if cache_enabled:
            cached = self._cache.get(cache_key)
            if cached is not None:
                return cached

        full_url = f"{BASE_URL}/{clean_path}/key/{self._api_key}/"
        last_exc: Exception | None = None

        for attempt in range(self.max_retries + 1):
            self._throttle()
            self._last_request_ts = time.monotonic()
            try:
                resp = self._client.get(full_url, timeout=self.timeout)
            except httpx.HTTPError as exc:
                last_exc = exc
                if attempt < self.max_retries:
                    time.sleep(self.backoff_base * (2**attempt))
                    continue
                raise BPSAPIError(
                    f"Gagal menghubungi Web API BPS: {mask_secret(str(exc), self._api_key)}"
                ) from exc

            if resp.status_code in _RETRYABLE_STATUS and attempt < self.max_retries:
                time.sleep(self.backoff_base * (2**attempt))
                continue

            if resp.status_code >= 400:
                detail = mask_secret(resp.text.strip()[:200], self._api_key)
                suffix = f" ({detail})" if detail else ""
                raise BPSAPIError(
                    f"HTTP {resp.status_code} saat mengakses {mask_secret(full_url, self._api_key)}{suffix}"
                )

            try:
                payload = resp.json()
            except ValueError as exc:
                raise BPSAPIError(
                    f"Respons bukan JSON valid dari {mask_secret(full_url, self._api_key)}"
                ) from exc

            if payload.get("status") != "OK":
                msg = mask_secret(str(payload.get("message", "Unknown API error")), self._api_key)
                raise BPSAPIError(f"Web API BPS mengembalikan status gagal: {msg}")

            if cache_enabled:
                self._cache.set(cache_key, payload)
            return payload

        raise BPSAPIError(
            f"Permintaan gagal setelah {self.max_retries + 1} percobaan: "
            f"{mask_secret(str(last_exc), self._api_key)}"
        )

    def _collect_paginated(
        self,
        path_template: str,
        *,
        max_pages: int | None = None,
        use_cache: bool | None = None,
    ) -> list[dict[str, Any]]:
        """Kumpulkan semua halaman dari endpoint list BPS (`data: [meta, items]`)."""
        items: list[dict[str, Any]] = []
        page = 1
        while True:
            payload = self._request_json(path_template.format(page=page), use_cache=use_cache)
            if payload.get("data-availability") == "list-not-available":
                break
            data = payload.get("data")
            if not isinstance(data, list) or len(data) < 2:
                break
            meta, page_items = data[0], data[1]
            if isinstance(page_items, list):
                items.extend(page_items)
            total_pages = int(meta.get("pages", 1)) if isinstance(meta, dict) else 1
            if page >= total_pages or (max_pages is not None and page >= max_pages):
                break
            page += 1
        return items

    # --- 5 Endpoint Inti ---

    def list_domains(
        self,
        domain_type: str = "all",
        *,
        query: str | None = None,
        use_cache: bool | None = None,
    ) -> list[dict[str, Any]]:
        """Ambil daftar domain wilayah BPS (`all`, `prov`, `kab`, `kabbyprov`)."""
        payload = self._request_json(f"domain/type/{domain_type}", use_cache=use_cache)
        data = payload.get("data")
        items = data[1] if isinstance(data, list) and len(data) >= 2 and isinstance(data[1], list) else []
        if query:
            needle = query.lower()
            items = [
                row
                for row in items
                if needle in str(row.get("domain_name", "")).lower()
                or needle in str(row.get("domain_id", "")).lower()
            ]
        return items

    def list_subjects(
        self,
        domain: str = "0000",
        *,
        max_pages: int | None = None,
        use_cache: bool | None = None,
    ) -> list[dict[str, Any]]:
        """Ambil daftar subjek statistik pada domain tertentu."""
        return self._collect_paginated(
            f"list/model/subject/lang/{self.lang}/domain/{domain}/page/{{page}}",
            max_pages=max_pages,
            use_cache=use_cache,
        )

    def list_variables(
        self,
        domain: str = "0000",
        *,
        subject_id: int | str | None = None,
        keyword: str | None = None,
        max_pages: int | None = None,
        use_cache: bool | None = None,
    ) -> list[dict[str, Any]]:
        """Ambil daftar variabel statistik (opsional filter subject/keyword)."""
        segments = [f"list/model/var/lang/{self.lang}/domain/{domain}"]
        if subject_id is not None:
            segments.append(f"subject/{subject_id}")
        if keyword:
            segments.append(f"keyword/{quote(keyword.strip())}")
        segments.append("page/{page}")
        return self._collect_paginated("/".join(segments), max_pages=max_pages, use_cache=use_cache)

    def list_static_tables(
        self,
        domain: str = "0000",
        *,
        keyword: str | None = None,
        max_pages: int | None = None,
        use_cache: bool | None = None,
    ) -> list[dict[str, Any]]:
        """Ambil katalog static table pada domain tertentu."""
        segments = [f"list/model/statictable/lang/{self.lang}/domain/{domain}"]
        if keyword:
            segments.append(f"keyword/{quote(keyword.strip())}")
        segments.append("page/{page}")
        return self._collect_paginated("/".join(segments), max_pages=max_pages, use_cache=use_cache)

    def list_years(
        self,
        domain: str,
        var_id: int | str,
        *,
        max_pages: int | None = None,
        use_cache: bool | None = None,
    ) -> list[dict[str, Any]]:
        """Ambil daftar tahun (`th_id`, `th`/`tahun`) yang tersedia untuk variabel tertentu."""
        return self._collect_paginated(
            f"list/model/th/lang/{self.lang}/domain/{domain}/var/{var_id}/page/{{page}}",
            max_pages=max_pages,
            use_cache=use_cache,
        )

    def _resolve_th_param(
        self,
        domain: str,
        var_id: int | str,
        *,
        th: int | str | None,
        years: int | str | list[int | str] | None,
        use_cache: bool | None,
    ) -> str:
        """Resolusi parameter wajib `th` BPS dari `th`, `years` kalender, atau auto-lookup."""
        if th is not None and str(th).strip():
            return str(th).strip()

        available = self.list_years(domain, var_id, use_cache=use_cache)
        if not available:
            raise BPSAPIError(
                f"Tidak ditemukan daftar tahun (`th`) untuk domain={domain}, var_id={var_id}."
            )

        label_to_id: dict[str, str] = {}
        all_ids: list[str] = []
        for row in available:
            th_id = str(row.get("th_id", "")).strip()
            label = str(row.get("th") or row.get("tahun") or "").strip()
            if th_id:
                all_ids.append(th_id)
                if label:
                    label_to_id[label] = th_id

        if years is None:
            return ";".join(all_ids)

        requested_labels = _expand_year_spec(years)
        matched = [label_to_id[yr] for yr in requested_labels if yr in label_to_id]
        if not matched:
            avail_labels = ", ".join(sorted(label_to_id.keys()))
            raise ValueError(
                f"Tahun {years!r} tidak tersedia untuk var_id={var_id}. Tersedia: {avail_labels}"
            )
        return ";".join(matched)

    def get_dynamic_table(
        self,
        domain: str,
        var_id: int | str,
        *,
        th: int | str | None = None,
        years: int | str | list[int | str] | None = None,
        vervar: int | str | None = None,
        turvar: int | str | None = None,
        turtahun: int | str | None = None,
        table_format: str = "long",
        domain_name: str | None = None,
        use_cache: bool | None = None,
    ) -> TableResult:
        """Ambil dan parse dynamic table BPS (`model/data`) ke format tidy/wide.

        Web API BPS mewajibkan parameter `th`. Jika `th` dan `years` tidak diisi,
        `bpstidy` otomatis membaca daftar tahun tersedia lewat `list_years()`.
        """
        from bpstidy.parsers.dynamic import parse_dynamic_table

        resolved_th = self._resolve_th_param(
            domain,
            var_id,
            th=th,
            years=years,
            use_cache=use_cache,
        )

        segments = [
            f"list/model/data/lang/{self.lang}/domain/{domain}/var/{var_id}",
            f"th/{resolved_th}",
        ]
        if vervar is not None:
            segments.append(f"vervar/{vervar}")
        if turvar is not None:
            segments.append(f"turvar/{turvar}")
        if turtahun is not None:
            segments.append(f"turtahun/{turtahun}")

        path = "/".join(segments)
        payload = self._request_json(path, use_cache=use_cache)
        return parse_dynamic_table(
            payload,
            domain_code=str(domain),
            domain_name=domain_name or self._resolve_domain_name(str(domain)),
            source_url=f"{BASE_URL}/{path}",
            table_format=table_format,
        )

    def get_static_table(
        self,
        domain: str,
        table_id: int | str,
        *,
        table_format: str = "long",
        raw: bool = False,
        domain_name: str | None = None,
        use_cache: bool | None = None,
    ) -> TableResult:
        """Ambil dan parse static table HTML BPS ke format tidy/wide atau raw fallback."""
        from bpstidy.parsers.static import parse_static_table

        path = f"view/model/statictable/lang/{self.lang}/domain/{domain}/id/{table_id}"
        payload = self._request_json(path, use_cache=use_cache)
        return parse_static_table(
            payload,
            domain_code=str(domain),
            domain_name=domain_name or self._resolve_domain_name(str(domain)),
            source_url=f"{BASE_URL}/{path}",
            table_format=table_format,
            raw=raw,
        )

    @staticmethod
    def _resolve_domain_name(domain_code: str) -> str:
        # shortcut: default domain label for common national code without extra API call;
        # upgrade to domain-catalog lookup cache if user requests automatic regional resolution.
        return "Indonesia" if domain_code == "0000" else ""


def _expand_year_spec(years: int | str | list[int | str]) -> list[str]:
    """Ekspansi spesifikasi tahun kalender: 2024, '2022:2024', '2022,2024', atau list."""
    if isinstance(years, int):
        return [str(years)]
    if isinstance(years, list):
        return [str(y).strip() for y in years if str(y).strip()]

    text = str(years).strip()
    if ":" in text:
        parts = text.split(":", maxsplit=1)
        start, end = int(parts[0].strip()), int(parts[1].strip())
        if start > end:
            start, end = end, start
        return [str(y) for y in range(start, end + 1)]

    return [p.strip() for p in re.split(r"[,;]", text) if p.strip()]
