# Cara Mengambil Data BPS ke Excel dan Python Otomatis (Plus Sitasi APA 7) Menggunakan `bpstidy`

Kalau kamu pernah mengolah data Badan Pusat Statistik (BPS) untuk tugas kuliah, skripsi, atau riset ekonomi, kamu pasti hafal dua kendala utamanya:

1. **Download manual tabel Excel dari web BPS** penuh dengan *merged cells*, header bertingkat, tanda `*`/`**`, dan simbol `-` yang bikin SPSS, Minitab, atau `pandas` error saat dibaca.
2. **Mengambil langsung dari Web API BPS (`webapi.bps.go.id`)** memang cepat, tapi struktur JSON-nya memakai *composite key* (`vervar + var + turvar + tahun + turtahun`) dan kode tahun internal (`th_id` seperti `124`, `125`), sehingga butuh waktu lama hanya untuk mengubahnya jadi tabel panel yang rapi.

Untuk memangkas kerja berulang ini, tersedia paket open-source *unofficial* bernama **`bpstidy`** di PyPI (Python SDK + CLI) dan GitHub (R native).

## 1. Daftar API Key BPS (Gratis, 2 Menit)

Karena ketentuan Web API BPS mewajibkan setiap pengguna memakai kredensial sendiri, daftar gratis dulu di `https://webapi.bps.go.id/developer/` untuk mendapatkan **App ID / API Key**, lalu simpan sebagai environment variable:

```powershell
$env:BPS_API_KEY = "API_KEY_BPS_ANDA"
```

*(Jika memakai Google Colab, simpan lewat menu **Secrets** lalu ambil dengan `userdata.get("BPS_API_KEY")`.)*

## 2. Instalasi `bpstidy`

```bash
pip install bpstidy
# Opsional jika ingin langsung konversi ke pandas DataFrame (Colab sudah punya pandas):
pip install "bpstidy[pandas]"
```

## 3. Cara Tercepat Tanpa Coding: CLI 1 Perintah (Siap Excel / SPSS / Minitab)

Cari kode wilayah dan ID variabel BPS langsung dari terminal:

```powershell
bpstidy domains --query "Jawa Timur"
bpstidy search "kemiskinan" --domain 0000
```

Misalnya kita ambil **Garis Kemiskinan Menurut Provinsi dan Daerah (`var=195`)** tahun 2023–2025:

```powershell
bpstidy fetch --domain 0000 --var 195 --years 2023:2025 --format long --out garis_kemiskinan.xlsx
```

Hasilnya berupa file `garis_kemiskinan.xlsx` berisi 2 sheet:
- **`Data`**: 1 baris header tanpa *merged cells*, kolom standar (`domain_code`, `vervar`, `turvar`, `year`, `period`, `value`, `unit`, `flag`), nilai numerik murni siap langsung masuk Excel, SPSS, atau Minitab.
- **`Metadata_Sitasi`**: atribusi resmi BPS, sitasi format **APA 7**, tanggal akses, URL sumber, serta catatan metodologis BPS (seperti keterangan pemekaran DOB Papua) yang sudah dibersihkan dari tag HTML.

Untuk tabel silang (*wide format*), cukup ubah `--format wide`:

```powershell
bpstidy fetch --domain 0000 --var 503 --years 2023:2025 --format wide --out p1_wide.xlsx
```

## 4. Memakai di Python / Google Colab

```python
from bpstidy import BPSClient

with BPSClient() as client:
    res = client.get_dynamic_table(
        domain="0000",
        var_id=195,
        years="2023:2025",
        table_format="long",
    )
    df = res.to_dataframe()
    print(df.head())
    print("\nSitasi APA 7:", res.citation.apa7)
```

`bpstidy` juga menyediakan:
- **Parser tabel statis HTML BPS** (`client.get_static_table(domain="0000", table_id=2264)`), lengkap dengan proteksi bug `rowspan` export Excel-HTML BPS.
- **Pembersih angka statistik otomatis**: format ribuan Indonesia (`625.400,50*`, `512.000`, `1 578 494`) otomatis jadi `float`, tanda `-`/`n/a` jadi `None`/`NaN`, dan tanda `*`/`**` dipisahkan ke kolom `flag` (`sementara`, `sangat_sementara`).
- **Cache SQLite lokal (24 jam) & rate-limiter bawaan** supaya hemat request dan aman terhadap ketentuan server BPS.

## Tautan Proyek
- **PyPI:** https://pypi.org/project/bpstidy/
- **GitHub (Python + R Native):** https://github.com/Helm00n/bpstidy
- **Dokumentasi:** https://helm00n.github.io/bpstidy/
