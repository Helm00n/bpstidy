"""Unit tests untuk BPSClient: auth, token masking, retry, cache, pagination, 5 endpoints."""

from __future__ import annotations

import json
from pathlib import Path

import httpx
import pytest

from bpstidy.client import BPSAPIError, BPSAuthError, BPSClient, mask_secret

FIXTURES = Path(__file__).resolve().parents[2] / "spec" / "fixtures"


def _load_json(name: str) -> dict:
    return json.loads((FIXTURES / name).read_text(encoding="utf-8"))


def test_missing_api_key_raises(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("BPS_API_KEY", raising=False)
    with pytest.raises(BPSAuthError):
        BPSClient()


def test_secret_masking_never_leaks_key(tmp_path: Path) -> None:
    secret = "SUPER_SECRET_TOKEN_999"
    assert secret not in mask_secret(
        f"https://webapi.bps.go.id/v1/api/domain/key/{secret}/", secret
    )

    def handler(request: httpx.Request) -> httpx.Response:
        return httpx.Response(500, json={"status": "Error"})

    http = httpx.Client(transport=httpx.MockTransport(handler))
    client = BPSClient(
        api_key=secret,
        rate_limit_per_sec=0,
        max_retries=1,
        backoff_base=0.0,
        cache_dir=tmp_path,
        http_client=http,
    )
    with pytest.raises(BPSAPIError) as exc_info:
        client.list_domains()
    assert secret not in str(exc_info.value)
    assert "REDACTED" in str(exc_info.value)


def test_retry_on_429_and_cache_hit(tmp_path: Path) -> None:
    calls = {"count": 0}
    domains_payload = _load_json("domains.json")

    def handler(request: httpx.Request) -> httpx.Response:
        calls["count"] += 1
        if calls["count"] == 1:
            return httpx.Response(429, text="Too Many Requests")
        return httpx.Response(200, json=domains_payload)

    http = httpx.Client(transport=httpx.MockTransport(handler))
    client = BPSClient(
        api_key="dummy_key",
        rate_limit_per_sec=0,
        max_retries=2,
        backoff_base=0.0,
        cache_dir=tmp_path,
        http_client=http,
    )

    first = client.list_domains(query="Jawa Timur")
    assert len(first) == 1
    assert first[0]["domain_id"] == "3500"
    assert calls["count"] == 2

    # Second call hits SQLite disk cache -> no extra HTTP call
    second = client.list_domains()
    assert len(second) == 3
    assert calls["count"] == 2


def test_pagination_collects_all_pages(tmp_path: Path) -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        url = str(request.url)
        if "/page/1/" in url:
            return httpx.Response(
                200,
                json={
                    "status": "OK",
                    "data-availability": "available",
                    "data": [
                        {"page": 1, "pages": 2, "per_page": 1, "count": 1, "total": 2},
                        [{"sub_id": 1, "title": "Subjek A"}],
                    ],
                },
            )
        return httpx.Response(
            200,
            json={
                "status": "OK",
                "data-availability": "available",
                "data": [
                    {"page": 2, "pages": 2, "per_page": 1, "count": 1, "total": 2},
                    [{"sub_id": 2, "title": "Subjek B"}],
                ],
            },
        )

    http = httpx.Client(transport=httpx.MockTransport(handler))
    client = BPSClient(
        api_key="dummy_key",
        rate_limit_per_sec=0,
        cache_dir=tmp_path,
        http_client=http,
    )
    subjects = client.list_subjects("0000")
    assert [s["sub_id"] for s in subjects] == [1, 2]


def test_dynamic_table_auto_resolves_required_th_and_calendar_years(tmp_path: Path) -> None:
    seen_urls: list[str] = []
    dyn_payload = _load_json("dynamic_annual.json")

    def handler(request: httpx.Request) -> httpx.Response:
        url = str(request.url)
        seen_urls.append(url)
        if "/model/th/" in url:
            return httpx.Response(
                200,
                json={
                    "status": "OK",
                    "data-availability": "available",
                    "data": [
                        {"page": 1, "pages": 1, "total": 2},
                        [{"th_id": 124, "th": "2024"}, {"th_id": 125, "th": "2025"}],
                    ],
                },
            )
        if "/model/data/" in url:
            return httpx.Response(200, json=dyn_payload)
        return httpx.Response(404, json={"status": "Error"})

    client = BPSClient(
        api_key="dummy_key",
        rate_limit_per_sec=0,
        cache_dir=tmp_path,
        http_client=httpx.Client(transport=httpx.MockTransport(handler)),
    )

    res_auto = client.get_dynamic_table("0000", 1953)
    assert len(res_auto.records) == 4
    assert any("/th/124;125/" in u for u in seen_urls)

    res_year = client.get_dynamic_table("0000", 1953, years="2024:2025")
    assert len(res_year.records) == 4


def _routing_client(tmp_path: Path, routes: dict[str, dict], lang: str = "ind") -> BPSClient:
    def handler(request: httpx.Request) -> httpx.Response:
        for needle, payload in routes.items():
            if needle in request.url.path:
                return httpx.Response(200, json=payload)
        return httpx.Response(404, text="not found")

    return BPSClient(
        api_key="dummy_key",
        lang=lang,
        rate_limit_per_sec=0,
        backoff_base=0.0,
        cache_dir=tmp_path,
        http_client=httpx.Client(transport=httpx.MockTransport(handler)),
    )


def test_regional_domain_name_resolved_for_citation(tmp_path: Path) -> None:
    client = _routing_client(
        tmp_path,
        {
            "domain/type/all": _load_json("domains.json"),
            "statictable": _load_json("static_html_table.json"),
        },
    )
    res = client.get_static_table("3500", 1491)
    assert res.citation.domain_name == "Provinsi Jawa Timur"
    assert res.citation.apa7.startswith("Badan Pusat Statistik Provinsi Jawa Timur.")


def test_static_table_uses_client_lang_locale(tmp_path: Path) -> None:
    payload = _load_json("static_html_table.json")
    payload["data"]["table"] = (
        "<table><tr><th>Wilayah</th><th>2024</th></tr>"
        "<tr><td>A</td><td>1,234</td></tr><tr><td>B</td><td>512</td></tr></table>"
    )
    client = _routing_client(tmp_path, {"statictable": payload}, lang="eng")
    res = client.get_static_table("0000", 1491)
    assert res.records[0]["value"] == 1234.0


def test_invalid_segment_rejected(tmp_path: Path) -> None:
    client = _routing_client(tmp_path, {})
    with pytest.raises(ValueError):
        client.get_static_table("0000/../x", 1)
    with pytest.raises(ValueError):
        client.list_years("0000", "195/key/abc")


def test_retry_after_header_respected(tmp_path: Path) -> None:
    client = _routing_client(tmp_path, {})
    resp = httpx.Response(429, headers={"Retry-After": "2"})
    assert client._retry_delay(resp, attempt=0) == 2.0
    assert client._retry_delay(httpx.Response(429, headers={"Retry-After": "999"}), 0) == 60.0


def test_cache_dir_not_created_when_cache_unused(tmp_path: Path) -> None:
    cache_dir = tmp_path / "never"
    BPSClient(api_key="dummy_key", cache_dir=cache_dir, use_cache=False)
    assert not cache_dir.exists()
