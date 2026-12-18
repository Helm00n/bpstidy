# Export CSV UTF-8 & Excel (.xlsx) 2 sheet (Data tanpa merged cells + Metadata_Sitasi)

#' Export a tidy BPS tibble to UTF-8 CSV
#'
#' @param tbl A tibble returned by [bps_dynamic()], [bps_static()],
#'   [bps_parse_dynamic()], or [bps_parse_static()].
#' @param path Output `.csv` file path.
#' @return Invisibly returns `path`.
#' @export
bps_export_csv <- function(tbl, path) {
  dir_path <- dirname(path)
  if (!dir.exists(dir_path)) dir.create(dir_path, recursive = TRUE, showWarnings = FALSE)
  utils::write.csv(tbl, file = path, row.names = FALSE, na = "", fileEncoding = "UTF-8")
  invisible(path)
}

#' Export a tidy BPS tibble to a 2-sheet Excel workbook
#'
#' Writes sheet `Data` (clean numeric values, frozen header, no merged cells)
#' and sheet `Metadata_Sitasi` (BPS attribution, APA 7 citation, methodology notes).
#'
#' @param tbl A tibble returned by [bps_dynamic()], [bps_static()],
#'   [bps_parse_dynamic()], or [bps_parse_static()].
#' @param path Output `.xlsx` file path.
#' @return Invisibly returns `path`.
#' @export
bps_export_xlsx <- function(tbl, path) {
  dir_path <- dirname(path)
  if (!dir.exists(dir_path)) dir.create(dir_path, recursive = TRUE, showWarnings = FALSE)

  wb <- openxlsx::createWorkbook()
  openxlsx::addWorksheet(wb, "Data")
  openxlsx::writeData(
    wb,
    sheet = "Data",
    x = as.data.frame(tbl),
    headerStyle = openxlsx::createStyle(textDecoration = "bold")
  )
  openxlsx::freezePane(wb, sheet = "Data", firstRow = TRUE)

  cit <- attr(tbl, "citation")
  warns <- attr(tbl, "warnings")
  openxlsx::addWorksheet(wb, "Metadata_Sitasi")
  if (!is.null(cit)) {
    fields <- c(
      "Judul", "ID Sumber", "Kode Domain", "Nama Domain",
      "Tanggal Akses", "URL Sumber", "Atribusi BPS", "Sitasi APA 7"
    )
    vals <- c(
      cit$title, cit$source_id, cit$domain_code, cit$domain_name,
      cit$accessed_date, cit$source_url, cit$bps_attribution, cit$apa7
    )
    if (!is.null(cit$methodology_note) && nzchar(cit$methodology_note)) {
      fields <- c(fields, "Catatan Metodologi")
      vals <- c(vals, cit$methodology_note)
    }
    fields <- c(fields, "Disclaimer")
    vals <- c(vals, cit$disclaimer)
    if (!is.null(warns) && length(warns) > 0L) {
      fields <- c(fields, "Peringatan")
      vals <- c(vals, paste(warns, collapse = "; "))
    }
    meta_df <- data.frame(Field = fields, Value = vals, stringsAsFactors = FALSE)
    openxlsx::writeData(
      wb,
      sheet = "Metadata_Sitasi",
      x = meta_df,
      headerStyle = openxlsx::createStyle(textDecoration = "bold")
    )
  }

  openxlsx::saveWorkbook(wb, file = path, overwrite = TRUE)
  invisible(path)
}
