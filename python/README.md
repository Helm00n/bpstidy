# bpstidy — Python SDK & CLI untuk Web API BPS (Statistics Indonesia)

Wrapper client open-source (*unofficial*) untuk **Web API Badan Pusat Statistik (BPS)** (`https://webapi.bps.go.id/v1/api/`) yang mengubah data mentah BPS menjadi tabel *tidy/panel* atau *wide* siap olah di **Excel, SPSS, Minitab, dan pandas**, lengkap dengan **sitasi resmi BPS + APA 7 otomatis**.

- **GitHub & Paket R Native:** https://github.com/Helm00n/bpstidy
- **Dokumentasi Web:** https://helm00n.github.io/bpstidy/

> **Disclaimer:** *Unofficial*, tidak berafiliasi dengan BPS. Seluruh data statistik tetap hak cipta Badan Pusat Statistik RI. Setiap pengguna wajib memakai API Key BPS masing-masing (`https://webapi.bps.go.id/developer/`).

## Fitur Utama
- **Auto-tidy `dynamictable` & `statictable`:** Dekode key gabungan BPS dan parse tabel HTML statis (termasuk proteksi bug `rowspan` Excel-HTML BPS + mode `raw=True`).
- **Pembersih angka statistik:** Normalisasi format angka Indonesia/Inggris (`625.400,50*`, `512.000`, `4,15`), ubah `-`/`NA` ke `None`, dan ekstrak tanda `*`/`**`/`***` (juga gaya catatan kaki `*)`), `r`, dan `e` ke kolom `flag`.
- **Tahun kalender otomatis:** Cukup pakai `years="2023:2025"` atau kosongkan (auto-fetch semua tahun tersedia) tanpa menghafal kode internal `th_id` BPS.
- **Export siap Excel/SPSS/Minitab:** `.xlsx` 2 sheet (`Data` tanpa *merged cells* + `Metadata_Sitasi` berisi atribusi BPS, APA 7, dan catatan metodologi) dan `.csv` UTF-8.
- **Aman ToS BPS:** `BPS_API_KEY` dibaca dari env/argumen (tersensor di log/error), rate-limiter 2 req/detik, retry/backoff, dan cache disk SQLite (TTL 24 jam).

## Instalasi

```bash
pip install bpstidy
# Opsional untuk .to_dataframe():
pip install "bpstidy[pandas]"
```

## Contoh Cepat (Python SDK)

```python
from bpstidy import BPSClient

with BPSClient() as client:  # membaca env var BPS_API_KEY
    res = client.get_dynamic_table(domain="0000", var_id=195, years="2023:2025")
    res.to_xlsx("garis_kemiskinan.xlsx")
    res.to_csv("garis_kemiskinan.csv")
    print(res.citation.apa7)
```

## Contoh Cepat (CLI 1 Perintah)

```bash
bpstidy domains --query "Jawa Timur"
bpstidy search "kemiskinan" --domain 0000
bpstidy fetch --domain 0000 --var 195 --years 2023:2025 --format long --out garis_kemiskinan.xlsx
bpstidy static --domain 0000 --id 2264 --out neraca_lahan_jawa.xlsx
```

## FAQ Singkat
- **Butuh API Key BPS sendiri?** Ya, daftar gratis di `https://webapi.bps.go.id/developer/` lalu set env var `BPS_API_KEY`.
- **Bisa di Google Colab?** Ya, jalankan `!pip install bpstidy`, ambil key dari Colab Secrets, lalu panggil `res.to_dataframe()`.
- **Ada versi R?** Ya, tersedia paket R native di repo GitHub: `remotes::install_github("Helm00n/bpstidy", subdir = "r")`.
