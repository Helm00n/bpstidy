"""Pembersih nilai statistik BPS: normalisasi angka ID/EN, missing value, dan flag."""

from __future__ import annotations

import math
import re
from typing import Any

MISSING_TOKENS: frozenset[str] = frozenset(
    {"", "-", "--", "—", "–", "na", "n/a", "null", "none", "t.a", "t.a.", "tidak tersedia", "..."}
)

_STAR_FLAGS: dict[int, str] = {
    3: "sangat_sangat_sementara",
    2: "sangat_sementara",
    1: "sementara",
}
_STAR_FLAG_RE = re.compile(r"^(.*?)\s*(\*{1,3})\s*\)?$")
_PLAIN_NUMBER_RE = re.compile(r"^[+-]?(?:\d+\.?\d*|\.\d+)$")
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
    - Simbol catatan statistik (`*`, `**`, `***`, juga gaya `*)`, serta `r`, `e`)
      diekstrak ke `flag`.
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
    star_match = _STAR_FLAG_RE.match(text)
    if star_match:
        flag = _STAR_FLAGS[len(star_match.group(2))]
        text = star_match.group(1).strip()

    if not flag:
        match = _LETTER_FLAG_RE.match(text)
        if match:
            text = match.group(1).strip()
            flag = "diperbaiki" if match.group(2).lower() == "r" else "estimasi"

    if text.lower() in MISSING_TOKENS:
        return None, flag or "tidak_tersedia"

    normalized = _normalize_number_string(text, locale=locale)
    if not _PLAIN_NUMBER_RE.match(normalized):
        return None, flag or f"non_numerik:{text}"
    return float(normalized), flag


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


_SEP_ONLY_RE = re.compile(r"[^\d.,]")
_NUMERIC_SHAPE_RE = re.compile(r"\d[\d.,]*\d")


def infer_number_locale(cells: list[str], default: str = "ind") -> str:
    """Tebak konvensi angka satu tabel (`ind`/`eng`) dari sel yang tidak ambigu.

    Dipakai agar `12.345` tidak dibaca sebagai ribuan bila tabel `ind` ternyata
    memakai titik desimal (atau sebaliknya). Jika tidak ada bukti, kembalikan `default`.
    """
    id_votes = en_votes = 0
    for cell in cells:
        text = _SEP_ONLY_RE.sub("", str(cell))
        if not _NUMERIC_SHAPE_RE.fullmatch(text):
            continue
        has_dot, has_comma = "." in text, "," in text
        if has_dot and has_comma:
            if text.rfind(",") > text.rfind("."):
                id_votes += 1
            else:
                en_votes += 1
        elif has_comma:
            if _EN_THOUSANDS_MULTI_RE.match(text):
                en_votes += 1
            elif len(text.rsplit(",", 1)[1]) != 3:
                id_votes += 1
        elif has_dot:
            if _ID_THOUSANDS_MULTI_RE.match(text):
                id_votes += 1
            elif len(text.rsplit(".", 1)[1]) != 3:
                en_votes += 1
    if id_votes > en_votes:
        return "ind"
    if en_votes > id_votes:
        return "eng"
    return default
