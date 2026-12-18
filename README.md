# bpstidy — Python, CLI & R Wrapper untuk Web API BPS (Statistics Indonesia)

[![PyPI version](https://img.shields.io/pypi/v/bpstidy.svg)](https://pypi.org/project/bpstidy/)
[![CI](https://github.com/Helm00n/bpstidy/actions/workflows/ci.yml/badge.svg)](https://github.com/Helm00n/bpstidy/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

**`bpstidy`** adalah wrapper client open-source (*unofficial*) untuk **Web API Badan Pusat Statistik (BPS)** (`https://webapi.bps.go.id/v1/api/`) di **Python (SDK + CLI)** dan **R native**. Dirancang khusus untuk mahasiswa, peneliti, dan analis data yang ingin mengambil data BPS langsung menjadi tabel *tidy/panel* atau *wide* siap olah di **Excel, SPSS, Minitab, Python (`pandas`), dan R (`tibble`)**, lengkap dengan **sitasi resmi BPS + APA 7 otomatis**.

- **PyPI:** https://pypi.org/project/bpstidy/
- **Dokumentasi Web:** https://helm00n.github.io/bpstidy/
- **GitHub:** https://github.com/Helm00n/bpstidy

> **Disclaimer:** Proyek ini bersifat *unofficial* dan tidak berafiliasi dengan Badan Pusat Statistik (BPS). Seluruh data statistik dan hak cipta data tetap milik BPS Republik Indonesia. Pengguna wajib mendaftar API Key masing-masing di `https://webapi.bps.go.id/developer/` dan mematuhi Syarat & Ketentuan Web API BPS.

## Kenapa Memakai `bpstidy`?
- **Auto-tidy & pembersih angka statistik BPS:** Dekode key gabungan `dynamictable` (`vervar+var+turvar+tahun+turtahun`), parsing HTML `statictable` (termasuk proteksi bug `rowspan` export Excel BPS + mode fallback `raw=True`), normalisasi angka ID/EN (`625.400,50*`, `512.000`, `4,15`), konversi `-`/`NA` ke kosong/numerik `None`/`NA`, serta pemisahan simbol (`*`, `**`, `***`, `r`, `e`) ke kolom `flag`.
- **Resolusi tahun kalender otomatis:** Tidak perlu menghafal kode internal `th_id` BPS (`124`, `125`) — cukup tulis `years="2023:2025"` atau kosongkan untuk menarik semua tahun tersedia.
- **Siap Excel, SPSS, dan Minitab:** Export `.xlsx` 2 sheet (`Data` tanpa *merged cells* + `Metadata_Sitasi` berisi atribusi BPS, APA 7, dan catatan metodologi BPS) dan `.csv` UTF-8.
- **Aman terhadap ToS BPS:** `BPS_API_KEY` hanya dibaca dari environment variable atau argumen runtime (disensor otomatis di log/error), dilengkapi rate-limiter (default 2 req/detik), retry/backoff, dan local SQLite disk cache (TTL 24 jam).
- **Paritas Python & R:** Kedua bahasa diuji di CI terhadap *golden fixtures* yang sama (`spec/fixtures/`, termasuk respons asli BPS) sehingga output tidy, nilai, dan `flag` konsisten untuk kasus yang tercakup fixture.

## Instalasi

### Python / Google Colab (PyPI)

```bash
pip install bpstidy
# Opsional, jika ingin memanggil .to_dataframe() ke pandas (Colab sudah bawaan pandas):
pip install "bpstidy[pandas]"
```

### R / RStudio (GitHub)

```r
# install.packages("remotes")
remotes::install_github("Helm00n/bpstidy", subdir = "r")
```

## Konfigurasi API Key BPS

Daftar gratis (~2 menit) di `https://webapi.bps.go.id/developer/`, lalu set environment variable:

```powershell
$env:BPS_API_KEY = "MASUKKAN_API_KEY_BPS_ANDA"
```

## Contoh Pemakaian

### 1. Python SDK

```python
from bpstidy import BPSClient

with BPSClient() as client:  # otomatis membaca env var BPS_API_KEY
    res = client.get_dynamic_table(domain="0000", var_id=195, years="2023:2025")
    res.to_xlsx("garis_kemiskinan_tidy.xlsx")
    res.to_csv("garis_kemiskinan_tidy.csv")
    print(res.citation.apa7)
```

### 2. CLI (Tanpa Coding — untuk Pengguna Excel / SPSS / Minitab)

```powershell
bpstidy domains --query "Jawa Timur"
bpstidy search "kemiskinan" --domain 0000
bpstidy years --domain 0000 --var 195
bpstidy fetch --domain 0000 --var 195 --years 2023:2025 --format long --out garis_kemiskinan.xlsx
bpstidy static --domain 0000 --id 2264 --out neraca_lahan_jawa.xlsx
```

### 3. R Native

```r
library(bpstidy)
Sys.setenv(BPS_API_KEY = "MASUKKAN_API_KEY_BPS_ANDA")

gk <- bps_dynamic(domain = "0000", var_id = 195, years = "2023:2025", format = "long")
bps_export_xlsx(gk, "garis_kemiskinan_r.xlsx")
attr(gk, "citation")$apa7
```

## FAQ (Pertanyaan Umum)

### Bagaimana cara mengambil data BPS ke Excel atau SPSS secara otomatis?
Instal `bpstidy` lewat `pip install bpstidy`, set `BPS_API_KEY`, lalu jalankan `bpstidy fetch --domain 0000 --var 195 --years 2023:2025 --format long --out data.xlsx`. File `.xlsx` yang dihasilkan bebas *merged cells* dengan kolom `value` numerik murni sehingga bisa langsung diimpor ke Excel, SPSS, atau Minitab, dilengkapi sheet `Metadata_Sitasi`.

### Apakah pengguna harus punya API Key BPS sendiri?
Ya. Server `webapi.bps.go.id` mewajibkan token valid pada setiap request, dan ketentuan BPS melarang token pribadi dibagikan/di-hardcode untuk pihak ketiga. Pendaftaran API Key di `https://webapi.bps.go.id/developer/` gratis dan cepat.

### Apa perbedaan `bpstidy` dengan wrapper BPS lain (`stadata` / `bpsr`)?
`bpstidy` berfokus pada kesiapan riset statistik lintas bahasa: menyediakan parser *long/tidy* + *wide* yang diuji setara di Python dan R, normalisasi simbol statistik BPS (`*`, `**`, `-`, angka ribuan spasi/titik) ke kolom `flag`, resolusi tahun kalender otomatis tanpa menghafal `th_id`, CLI export 1 perintah, serta generator sitasi APA 7 & catatan metodologi BPS otomatis.

### Apakah `bpstidy` bisa dipakai di Google Colab?
Ya. Jalankan `!pip install bpstidy`, simpan token di menu **Secrets** Colab (`userdata.get("BPS_API_KEY")`), lalu panggil `res.to_dataframe()` (pandas sudah bawaan di Colab) atau `res.to_xlsx(...)`.

## Lisensi
MIT — lihat [LICENSE](LICENSE).
