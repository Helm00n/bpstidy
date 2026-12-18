# Generator sitasi resmi BPS + APA 7 (paritas 1:1 dengan python/src/bpstidy/citation.py)

.bps_bulan_id <- c(
  "Januari", "Februari", "Maret", "April", "Mei", "Juni",
  "Juli", "Agustus", "September", "Oktober", "November", "Desember"
)

#' Build official BPS attribution and APA 7 citation metadata
#'
#' @param title Dataset or table title.
#' @param source_id Variable ID or `static:<table_id>` identifier.
#' @param domain_code Four-digit BPS regional domain code (e.g. `"0000"`).
#' @param domain_name Optional human-readable regional name.
#' @param source_url Source endpoint URL without API key.
#' @param published_year Optional four-digit publication/update year.
#' @param methodology_note Optional cleaned methodological footnote from BPS.
#' @param accessed_on Access date (`Date`). Defaults to `Sys.Date()`.
#' @return A named list containing attribution, APA 7 citation, and disclaimer.
#' @export
#' @examples
#' bps_build_citation("Persentase Penduduk Miskin", "195", "0000", "Indonesia")
bps_build_citation <- function(
  title,
  source_id,
  domain_code,
  domain_name = "",
  source_url = "https://webapi.bps.go.id/",
  published_year = NULL,
  methodology_note = "",
  accessed_on = Sys.Date()
) {
  access_dt <- as.Date(accessed_on)
  iso_date <- format(access_dt, "%Y-%m-%d")
  day_num <- as.integer(format(access_dt, "%d"))
  month_num <- as.integer(format(access_dt, "%m"))
  year_num <- format(access_dt, "%Y")
  indo_date <- paste(day_num, .bps_bulan_id[[month_num]], year_num)
  # APA 7: tahun terbit tidak diketahui ditulis (t.t.) = tanpa tahun, bukan tahun akses.
  pub_yr <- if (!is.null(published_year) && nzchar(published_year)) published_year else "t.t."

  wilayah <- if (nzchar(domain_name) && tolower(domain_name) != "indonesia") {
    paste0(" ", domain_name)
  } else {
    ""
  }
  instansi <- paste0("Badan Pusat Statistik", wilayah)

  bps_attribution <- sprintf(
    'Sumber: %s (BPS), "%s" (ID: %s, Domain: %s), diakses melalui Web API BPS pada %s.',
    instansi, title, source_id, domain_code, indo_date
  )
  apa7 <- sprintf(
    "%s. (%s). %s [Dataset]. Diakses %s, dari %s",
    instansi, pub_yr, title, indo_date, source_url
  )

  list(
    title = title,
    source_id = source_id,
    domain_code = domain_code,
    domain_name = domain_name,
    accessed_date = iso_date,
    source_url = source_url,
    bps_attribution = bps_attribution,
    apa7 = apa7,
    methodology_note = methodology_note,
    disclaimer = paste0(
      "Data diperoleh melalui wrapper unofficial bpstidy dari Web API resmi BPS ",
      "(webapi.bps.go.id). Hak cipta data tetap milik Badan Pusat Statistik."
    )
  )
}
