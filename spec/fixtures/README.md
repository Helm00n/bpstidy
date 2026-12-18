# Golden Fixtures (`spec/fixtures/`)

Fixture di folder ini dipakai lintas bahasa (Python v0.1 dan R v0.2) untuk memastikan output parser 100% identik.

## Status Bukti Saat Ini
- `domains.json`, `subjects.json`, `variables.json`, `dynamic_annual.json`, `dynamic_monthly_flags.json`, dan `static_html_table.json` saat ini berstatus **`[ILLUSTRATIVE]`** (dimodelkan sesuai skema resmi BPS Web API v1 karena `BPS_API_KEY` belum tersedia saat inisialisasi Batch 1).
- Setelah Anda memiliki API Key aktif dari `https://webapi.bps.go.id/developer/`, jalankan `python scripts/record_fixtures.py` untuk merekam respons JSON asli BPS ke `spec/fixtures/recorded/` (seluruh token disensor otomatis) dan menjalankan validasi silang Fase 4.
