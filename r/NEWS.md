# bpstidy 0.2.1

* Cache now stores the raw API response text, so values read back from the
  cache are identical to a fresh request (previously numbers were rounded to
  4 decimals).
* Footnote flags written as `*)`, `**)`, `***)` are recognised; `***` now maps
  to `sangat_sangat_sementara` (previously `diperbaiki`).
* Strings such as `nan`, `inf` or `1_000` are no longer parsed as numbers.
* Static tables: number convention (`ind`/`eng`) is inferred per table with a
  warning when it differs from `lang`; group heading rows without values are
  skipped; oversized `rowspan`/`colspan` are capped.
* Regional data are cited with the official name (e.g. "Badan Pusat Statistik
  Provinsi Jawa Timur"); unknown publication year is written `(t.t.)`.
* Friendly error for non-JSON responses, retry on connection failures, and
  validation of URL segments (`domain`, `var_id`, `table_id`, `th`, `lang`).
* CSV export writes a UTF-8 byte order mark for Excel on Windows.
* New `bps_cache_clear()`; cache location can be set with
  `options(bpstidy.cache_dir = ...)`.
* Examples added to all exported functions.

# bpstidy 0.2.0

* Initial CRAN submission.
