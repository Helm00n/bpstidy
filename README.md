# bpstidy

Wrapper client open-source (*unofficial*) untuk **Web API Badan Pusat Statistik (BPS)** (`https://webapi.bps.go.id/v1/api/`) yang mengubah data mentah BPS menjadi tabel rapi (*long/tidy* dan *wide*), siap diolah di **Excel, SPSS, Minitab, Python, maupun R**, lengkap dengan sitasi resmi BPS otomatis.

> **Disclaimer:** Proyek ini bersifat *unofficial* dan tidak berafiliasi dengan Badan Pusat Statistik (BPS). Seluruh data statistik dan hak cipta data tetap milik BPS Republik Indonesia. Pengguna wajib mendaftar API Key masing-masing di `https://webapi.bps.go.id/developer/` dan mematuhi Syarat & Ketentuan Web API BPS.

## Fitur Utama (v0.1 — Python)
- **Kepatuhan ToS BPS bawaan:** `BPS_API_KEY` hanya dibaca dari environment variable atau argumen runtime, tidak pernah dicatat di log/error/cache, dilengkapi rate-limiter konservatif (default 2 req/detik), retry/backoff, dan local disk cache (SQLite, TTL 24 jam).
- **5 endpoint inti:** `domain`, `subject`, `var`, `dynamictable` (`model/data`), dan `statictable`.
- **Parser *tidy* & pembersih statistik:** Dekode key gabungan `dynamictable` (`vervar+var+turvar+tahun+turtahun`), parsing tabel HTML `statictable` (termasuk `rowspan`/`colspan` + mode fallback `raw=True`), normalisasi angka ID/EN, konversi `-`/`NA` ke kosong/numerik `None`/`NaN`, serta ekstraksi simbol (`*`, `**`, `***`) ke kolom `flag`.
- **Export siap riset & CLI:** Export `.csv` (UTF-8) dan `.xlsx` (2 sheet: `Data` tanpa *merged cells* + `Metadata_Sitasi` berisi atribusi BPS & APA 7) melalui SDK maupun CLI 1 perintah.

## Instalasi Lokal (Pengembangan)

```powershell
cd python
pip install -e ".[dev]"
```

## Konfigurasi API Key

```powershell
$env:BPS_API_KEY = "MASUKKAN_API_KEY_BPS_ANDA"
```

## Contoh Pemakaian

### Python SDK

```python
from bpstidy import BPSClient

client = BPSClient()  # otomatis membaca env var BPS_API_KEY
res = client.get_dynamic_table(domain="0000", var_id=1953)
res.to_xlsx("kemiskinan_tidy.xlsx")
res.to_csv("kemiskinan_tidy.csv")
print(res.citation.apa7)
```

### CLI (untuk Pengguna Excel / SPSS / Minitab)

```powershell
bpstidy domains --query "Jawa Timur"
bpstidy search "inflasi" --domain 3500
bpstidy fetch --domain 0000 --var 1953 --format long --out kemiskinan.xlsx
bpstidy static --domain 0000 --id 1491 --out tabel_statis.xlsx
```

## Merekam Fixture Asli BPS (Sebelum QA Silang)

```powershell
$env:BPS_API_KEY = "MASUKKAN_API_KEY_BPS_ANDA"
python scripts/record_fixtures.py --domain 0000 --var 1953 --static-id 1491
```

Script ini menyimpan respons JSON asli BPS ke `spec/fixtures/recorded/` dengan menyensor `api_key` secara otomatis.

## Paket R Native (`r/`, v0.2)

Paket R native memakai spesifikasi `spec/schema.json` dan lulus 100% *golden fixtures* yang sama dengan Python (termasuk data live BPS).

```r
# Instal lokal dari folder r/
install.packages("r", repos = NULL, type = "source")

library(bpstidy)
Sys.setenv(BPS_API_KEY = "MASUKKAN_API_KEY_BPS_ANDA")

gk <- bps_dynamic(domain = "0000", var_id = 195, years = "2023:2025", format = "long")
bps_export_xlsx(gk, "kemiskinan_r.xlsx")
attr(gk, "citation")$apa7
```

## Lisensi
MIT — lihat [LICENSE](LICENSE).
