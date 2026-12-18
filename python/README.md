# bpstidy (Python SDK & CLI)

Unofficial tidy-data Python SDK & CLI untuk Web API Badan Pusat Statistik (BPS) (`https://webapi.bps.go.id/v1/api/`).

## Instalasi

```bash
pip install bpstidy
```

## Contoh Cepat

```python
from bpstidy import BPSClient

with BPSClient() as client:  # membaca env var BPS_API_KEY
    res = client.get_dynamic_table(domain="0000", var_id=195, years="2023:2025")
    res.to_xlsx("garis_kemiskinan.xlsx")
    print(res.citation.apa7)
```

Dokumentasi lengkap, CLI, dan paket R native tersedia di [GitHub](https://github.com/Helm00n/bpstidy).
