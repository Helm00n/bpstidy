"""Unit tests untuk pembersih angka, missing values, dan ekstraksi flag BPS."""

from __future__ import annotations

import pytest

from bpstidy.cleaner import clean_value


@pytest.mark.parametrize(
    ("raw", "locale", "expected_val", "expected_flag"),
    [
        (4.3, "ind", 4.3, ""),
        (100, "ind", 100.0, ""),
        ("4,15", "ind", 4.15, ""),
        ("625.400,50*", "ind", 625400.5, "sementara"),
        ("630.100,00**", "ind", 630100.0, "sangat_sementara"),
        ("1.250.000***", "ind", 1250000.0, "sangat_sangat_sementara"),
        ("5,2*)", "ind", 5.2, "sementara"),
        ("1.234,5 **)", "ind", 1234.5, "sangat_sementara"),
        ("nan", "ind", None, "non_numerik:nan"),
        ("inf", "ind", None, "non_numerik:inf"),
        ("1_000", "ind", None, "non_numerik:1_000"),
        ("512.000", "ind", 512000.0, ""),
        ("0.125", "ind", 0.125, ""),
        ("1,234.50", "eng", 1234.5, ""),
        ("12.5r", "ind", 12.5, "diperbaiki"),
        ("45,2 e", "ind", 45.2, "estimasi"),
        ("-", "ind", None, "tidak_tersedia"),
        ("n/a", "ind", None, "tidak_tersedia"),
        ("NA", "ind", None, "tidak_tersedia"),
        ("", "ind", None, "tidak_tersedia"),
        (None, "ind", None, "tidak_tersedia"),
    ],
)
def test_clean_value_cases(
    raw: object,
    locale: str,
    expected_val: float | None,
    expected_flag: str,
) -> None:
    val, flag = clean_value(raw, locale=locale)
    assert val == expected_val
    assert flag == expected_flag


def test_infer_number_locale() -> None:
    from bpstidy.cleaner import infer_number_locale

    assert infer_number_locale(["4.15", "12.345", "-"], default="ind") == "eng"
    assert infer_number_locale(["4,15", "12.345"], default="eng") == "ind"
    assert infer_number_locale(["12.345", "t.a."], default="ind") == "ind"
    assert infer_number_locale([], default="eng") == "eng"
