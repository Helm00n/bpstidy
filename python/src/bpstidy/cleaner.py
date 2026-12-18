"""Pembersih nilai statistik BPS: normalisasi angka ID/EN, missing value, dan flag."""

from __future__ import annotations

import math
import re
from typing import Any

MISSING_TOKENS: frozenset[str] = frozenset(
    {"", "-", "--", "—", "–", "na", "n/a", "null", "none", "t.a", "t.a.", "tidak tersedia", "..."}
)

_TRAILING_FLAGS: tuple[tuple[str, str], ...] = (
    ("***", "diperbaiki"),
    ("**", "sangat_sementara"),
    ("*", "sementara"),
)
_LETTER_FLAG_RE = re.compile(r"^([+-]?[\d.,\s]+?)\s*([reRE])\)?$")
_ID_THOUSANDS_SINGLE_RE = re.compile(r"^[+-]?[1-9]\d{0,2}\.\d{3}$")
_ID_THOUSANDS_MULTI_RE = re.compile(r"^[+-]?\d{1,3}(?:\.\d{3}){2,}$")
_EN_THOUSANDS_MULTI_RE = re.compile(r"^[+-]?\d{1,3}(?:,\d{3}){2,}$")
_EN_THOUSANDS_SINGLE_RE = re.compile(r"^[+-]?[1-9]\d{0,2},\d{3}$")


def clean_value(raw: Any, *, locale: str = "ind") -> tuple[float | None, str]:
    """Konversi nilai mentah BPS menjadi `(float | None, flag)`.

    Aturan:
    - Nilai numerik murni (`int`/`float`) langsung dikembalikan tanpa flag.
    - Simbol missing (`-`, `NA`, `n/a`, kosong) -> `(None, "tidak_tersedia")`.
    - Simbol catatan statistik (`*`, `**`, `***`, `r`, `e`) diekstrak ke `flag`.
    - Pemisah ribuan/desimal Indonesia (`1.234,50`, `512.000`, `4,15`) dan Inggris
      (`1,234.50`, `4.3`) dinormalisasi menjadi `float`.
    """
    if raw is None:
        return None, "tidak_tersedia"

    if isinstance(raw, bool):
        return None, "tidak_valid"

    if isinstance(raw, (int, float)):
        val = float(raw)
        if math.isnan(val) or math.isinf(val):
            return None, "tidak_tersedia"
        return val, ""

    text = str(raw).strip()
    if text.lower() in MISSING_TOKENS:
        return None, "tidak_tersedia"

    flag = ""
    for marker, label in _TRAILING_FLAGS:
        if text.endswith(marker):
            flag = label
            text = text[: -len(marker)].strip()
            break

    if not flag:
        match = _LETTER_FLAG_RE.match(text)
        if match:
            text = match.group(1).strip()
            flag = "diperbaiki" if match.group(2).lower() == "r" else "estimasi"

    if text.lower() in MISSING_TOKENS:
        return None, flag or "tidak_tersedia"

    normalized = _normalize_number_string(text, locale=locale)
    try:
        return float(normalized), flag
    except ValueError:
        return None, flag or f"non_numerik:{text}"


def _normalize_number_string(text: str, *, locale: str = "ind") -> str:
    cleaned = text.replace("\u00a0", "").replace(" ", "")
    has_dot = "." in cleaned
    has_comma = "," in cleaned

    if has_dot and has_comma:
        if cleaned.rfind(",") > cleaned.rfind("."):
            return cleaned.replace(".", "").replace(",", ".")
        return cleaned.replace(",", "")

    if has_comma:
        if _EN_THOUSANDS_MULTI_RE.match(cleaned):
            return cleaned.replace(",", "")
        if locale == "eng" and _EN_THOUSANDS_SINGLE_RE.match(cleaned):
            return cleaned.replace(",", "")
        return cleaned.replace(",", ".")

    if has_dot:
        if _ID_THOUSANDS_MULTI_RE.match(cleaned):
            return cleaned.replace(".", "")
        if locale == "ind" and _ID_THOUSANDS_SINGLE_RE.match(cleaned):
            return cleaned.replace(".", "")

    return cleaned
