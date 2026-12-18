# bpstidy

[![PyPI version](https://img.shields.io/pypi/v/bpstidy.svg)](https://pypi.org/project/bpstidy/)
[![CI](https://github.com/Helm00n/bpstidy/actions/workflows/ci.yml/badge.svg)](https://github.com/Helm00n/bpstidy/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Wrapper client open-source (*unofficial*) untuk **Web API Badan Pusat Statistik (BPS)** (`https://webapi.bps.go.id/v1/api/`) yang mengubah data mentah BPS menjadi tabel rapi (*long/tidy* dan *wide*), siap diolah di **Excel, SPSS, Minitab, Python, maupun R**, lengkap dengan sitasi resmi BPS otomatis.

> **Disclaimer:** Proyek ini bersifat *unofficial* dan tidak berafiliasi dengan Badan Pusat Statistik (BPS). Seluruh data statistik dan hak cipta data tetap milik BPS Republik Indonesia. Pengguna wajib mendaftar API Key masing-masing di `https://webapi.bps.go.id/developer/` dan mematuhi Syarat & Ketentuan Web API BPS.

## Fitur Utama
- **Kepatuhan ToS BPS bawaan:** `BPS_API_KEY` hanya dibaca dari environment variable atau argumen runtime, tidak pernah dicatat di log/error/cache, dilengkapi rate-limiter konservatif (default 2 req/detik), retry/backoff, dan local disk cache (SQLite, TTL 24 jam).
- **Endpoint inti & resolusi tahun otomatis:** `domain`, `subject`, `var`, `th` (tahun), `dynamictable` (`model/data`), dan `statictable` — mendukung tahun kalender (`--years 2023:2025`) atau otomatis menarik semua tahun tersedia.
- **Parser *tidy* & pembersih statistik:** Dekode key gabungan `dynamictable`, parsing tabel HTML `statictable` (termasuk proteksi bug `rowspan` export Excel BPS + mode fallback `raw=True`), normalisasi angka ID/EN, konversi `-`/`NA` ke `None`/`NA`, serta ekstraksi simbol (`*`, `**`, `***`) ke kolom `flag`.
- **Export siap riset & CLI:** Export `.csv` (UTF-8) dan `.xlsx` (2 sheet: `Data` tanpa *merged cells* + `Metadata_Sitasi` berisi atribusi BPS, APA 7, dan catatan metodologi BPS).

## Instalasi

### Python (PyPI)

```powershell
pip install bpstidy
# Opsional, jika ingin memanggil .to_dataframe() ke pandas:
pip install "bpstidy[pandas]"
```

### R Native (GitHub)

```r
# install.packages("remotes")
remotes::install_github("Helm00n/bpstidy", subdir = "r")
```

## Konfigurasi API Key

Daftar gratis di `https://webapi.bps.go.id/developer/`, lalu set environment variable:

```powershell
$env:BPS_API_KEY = "MASUKKAN_API_KEY_BPS_ANDA"
```

## Contoh Pemakaian

### Python SDK

```python
from bpstidy import BPSClient

with BPSClient() as client:  # otomatis membaca env var BPS_API_KEY
    res = client.get_dynamic_table(domain="0000", var_id=195, years="2023:2025")
    res.to_xlsx("garis_kemiskinan_tidy.xlsx")
    res.to_csv("garis_kemiskinan_tidy.csv")
    print(res.citation.apa7)
```

### CLI (untuk Pengguna Excel / SPSS / Minitab)

```powershell
bpstidy domains --query "Jawa Timur"
bpstidy search "kemiskinan" --domain 0000
bpstidy years --domain 0000 --var 195
bpstidy fetch --domain 0000 --var 195 --years 2023:2025 --format long --out garis_kemiskinan.xlsx
bpstidy static --domain 0000 --id 2264 --out neraca_lahan_jawa.xlsx
```

### R Native

```r
library(bpstidy)
Sys.setenv(BPS_API_KEY = "MASUKKAN_API_KEY_BPS_ANDA")

gk <- bps_dynamic(domain = "0000", var_id = 195, years = "2023:2025", format = "long")
bps_export_xlsx(gk, "garis_kemiskinan_r.xlsx")
attr(gk, "citation")$apa7
```

## Merekam Fixture Asli BPS (Kontributor)

```powershell
$env:BPS_API_KEY = "MASUKKAN_API_KEY_BPS_ANDA"
python scripts/record_fixtures.py --domain 0000 --var 195 --static-id 2264
```

Script ini menyimpan respons JSON asli BPS ke `spec/fixtures/recorded/` dengan menyensor `api_key` secara otomatis.

## Lisensi
MIT — lihat [LICENSE](LICENSE).
