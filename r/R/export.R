# Export CSV UTF-8 & Excel (.xlsx) 2 sheet (Data tanpa merged cells + Metadata_Sitasi)

#' Export a tidy BPS tibble to UTF-8 CSV
#'
#' Writes a UTF-8 CSV with a byte order mark so Excel on Windows opens it correctly.
#'
#' @param tbl A tibble returned by [bps_dynamic()], [bps_static()],
#'   [bps_parse_dynamic()], or [bps_parse_static()].
#' @param path Output `.csv` file path.
#' @return Invisibly returns `path`.
#' @export
#' @examples
#' payload <- jsonlite::fromJSON(
#'   system.file("extdata", "fixtures", "dynamic_annual.json", package = "bpstidy"),
#'   simplifyVector = FALSE
#' )
#' tbl <- bps_parse_dynamic(payload, "0000", "Indonesia")
#' bps_export_csv(tbl, tempfile(fileext = ".csv"))
bps_export_csv <- function(tbl, path) {
  dir_path <- dirname(path)
  if (!dir.exists(dir_path)) dir.create(dir_path, recursive = TRUE, showWarnings = FALSE)
  writeBin(as.raw(c(0xef, 0xbb, 0xbf)), path) # BOM agar Excel Windows membaca UTF-8 dengan benar
  con <- file(path, open = "a", encoding = "UTF-8")
  on.exit(close(con), add = TRUE)
  utils::write.csv(as.data.frame(tbl), file = con, row.names = FALSE, na = "")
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
#' @examples
#' payload <- jsonlite::fromJSON(
#'   system.file("extdata", "fixtures", "dynamic_annual.json", package = "bpstidy"),
#'   simplifyVector = FALSE
#' )
#' tbl <- bps_parse_dynamic(payload, "0000", "Indonesia")
#' bps_export_xlsx(tbl, tempfile(fileext = ".xlsx"))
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
