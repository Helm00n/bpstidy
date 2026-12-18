# Tarik Data Panel BPS di R Tanpa Ribet Parsing JSON Menggunakan `bpstidy`

Bagi mahasiswa statistika, ekonom, dan pengguna R/RStudio di Indonesia, menarik data dari Web API BPS (`webapi.bps.go.id`) sering menyita waktu di tahap pembersihan: key `datacontent` digabung tanpa pemisah, kode tahun memakai ID internal (`th_id`), dan angka kadang membawa simbol catatan seperti `*` atau `-`.

Paket R native **`bpstidy`** menyelesaikan masalah ini secara langsung — mengubah respons API BPS menjadi `tibble` rapi (*long/panel* atau *wide*), lengkap dengan fungsi export Excel 2 sheet dan sitasi APA 7 otomatis.

## 1. Instalasi di RStudio

```r
install.packages("remotes")
remotes::install_github("Helm00n/bpstidy", subdir = "r")
```

## 2. Pasang API Key BPS

Daftar gratis di `https://webapi.bps.go.id/developer/`, lalu set di sesi R (atau simpan di `.Renviron`):

```r
Sys.setenv(BPS_API_KEY = "API_KEY_BPS_ANDA")
```

## 3. Cari Variabel & Tarik Data Panel BPS

```r
library(bpstidy)

# Cari kode wilayah dan variabel
bps_domains(query = "Jawa Timur")
bps_variables(domain = "0000", keyword = "kemiskinan", max_pages = 2)

# Tarik data Garis Kemiskinan (var 195) tahun 2023-2025 dalam format tidy/panel
gk <- bps_dynamic(
  domain = "0000",
  var_id = 195,
  years = "2023:2025",
  format = "long"
)

head(gk)
```

Kamu tidak perlu tahu kode internal `th_id` BPS (`123;124;125`); `bpstidy` otomatis menerjemahkan `years = "2023:2025"` lewat endpoint `/list/model/th/`.

## 4. Cek Sitasi APA 7 & Export Excel 2 Sheet

Setiap `tibble` hasil `bps_dynamic()` atau `bps_static()` menyimpan metadata sitasi dan catatan metodologi BPS:

```r
cit <- attr(gk, "citation")
cat(cit$apa7, "\n")
cat(cit$methodology_note, "\n")

# Export langsung ke Excel (Sheet Data tanpa merged cells + Sheet Metadata_Sitasi)
bps_export_xlsx(gk, "garis_kemiskinan_2023_2025.xlsx")
bps_export_csv(gk, "garis_kemiskinan_2023_2025.csv")
```

## 5. Setara dengan Versi Python

Menariknya, parser R `bpstidy` diuji terhadap *golden fixtures* yang sama dengan versi Python (`pip install bpstidy`). Artinya, jika satu tim riset bekerja lintas Python dan R, hasil tabel dan penanganan *missing value*/*flag* konsisten untuk kasus yang tercakup fixture, dan setiap perubahan diuji otomatis di CI untuk kedua bahasa.

- **GitHub:** https://github.com/Helm00n/bpstidy
- **PyPI (versi Python):** https://pypi.org/project/bpstidy/
- **Dokumentasi:** https://helm00n.github.io/bpstidy/
