# Pembersih nilai statistik BPS (paritas 1:1 dengan python/src/bpstidy/cleaner.py)

.bps_missing_tokens <- c(
  "", "-", "--", "\u2014", "\u2013", "na", "n/a", "null", "none",
  "t.a", "t.a.", "tidak tersedia", "..."
)

.bps_star_flags <- c("sementara", "sangat_sementara", "sangat_sangat_sementara")

.normalize_number_string <- function(text, locale = "ind") {
  cleaned <- gsub("[\u00a0 ]+", "", text)
  has_dot <- grepl("\\.", cleaned)
  has_comma <- grepl(",", cleaned)

  if (has_dot && has_comma) {
    last_dot <- max(gregexpr("\\.", cleaned)[[1]])
    last_comma <- max(gregexpr(",", cleaned)[[1]])
    if (last_comma > last_dot) {
      return(gsub(",", ".", gsub("\\.", "", cleaned)))
    }
    return(gsub(",", "", cleaned))
  }

  if (has_comma) {
    if (grepl("^[+-]?\\d{1,3}(?:,\\d{3}){2,}$", cleaned, perl = TRUE)) {
      return(gsub(",", "", cleaned))
    }
    if (identical(locale, "eng") && grepl("^[+-]?[1-9]\\d{0,2},\\d{3}$", cleaned, perl = TRUE)) {
      return(gsub(",", "", cleaned))
    }
    return(gsub(",", ".", cleaned))
  }

  if (has_dot) {
    if (grepl("^[+-]?\\d{1,3}(?:\\.\\d{3}){2,}$", cleaned, perl = TRUE)) {
      return(gsub("\\.", "", cleaned))
    }
    if (identical(locale, "ind") && grepl("^[+-]?[1-9]\\d{0,2}\\.\\d{3}$", cleaned, perl = TRUE)) {
      return(gsub("\\.", "", cleaned))
    }
  }

  cleaned
}

#' Clean and normalize a raw BPS statistical value
#'
#' Normalizes Indonesian and English number strings, maps missing tokens
#' (`-`, `NA`, `n/a`, empty) to `NA_real_`, and extracts statistical note
#' markers (`*`, `**`, `***`, footnote style `*)`, `r`, `e`) into a standardized `flag`.
#'
#' @param raw Raw scalar value from a BPS JSON or HTML table cell.
#' @param locale Locale hint (`"ind"` or `"eng"`). Defaults to `"ind"`.
#' @return A list with numeric `value` and character `flag`.
#' @export
#' @examples
#' bps_clean_value("625.400,50*")
#' bps_clean_value("-")
bps_clean_value <- function(raw, locale = "ind") {
  if (is.null(raw) || length(raw) == 0L || (length(raw) == 1L && is.na(raw))) {
    return(list(value = NA_real_, flag = "tidak_tersedia"))
  }

  if (is.logical(raw)) {
    return(list(value = NA_real_, flag = "tidak_valid"))
  }

  if (is.numeric(raw)) {
    val <- as.numeric(raw[[1]])
    if (is.na(val) || !is.finite(val)) {
      return(list(value = NA_real_, flag = "tidak_tersedia"))
    }
    return(list(value = val, flag = ""))
  }

  text <- trimws(as.character(raw[[1]]))
  if (tolower(text) %in% .bps_missing_tokens) {
    return(list(value = NA_real_, flag = "tidak_tersedia"))
  }

  flag <- ""
  star <- regmatches(text, regexec("^(.*?)\\s*(\\*{1,3})\\s*\\)?$", text, perl = TRUE))[[1]]
  if (length(star) == 3L) {
    flag <- .bps_star_flags[[nchar(star[[3]])]]
    text <- trimws(star[[2]])
  }

  if (!nzchar(flag)) {
    m <- regexec("^([+-]?[0-9.,[:space:]]+?)\\s*([reRE])\\)?$", text)
    parts <- regmatches(text, m)[[1]]
    if (length(parts) == 3L) {
      text <- trimws(parts[[2]])
      flag <- if (tolower(parts[[3]]) == "r") "diperbaiki" else "estimasi"
    }
  }

  if (tolower(text) %in% .bps_missing_tokens) {
    return(list(value = NA_real_, flag = if (nzchar(flag)) flag else "tidak_tersedia"))
  }

  normalized <- .normalize_number_string(text, locale = locale)
  parsed <- if (grepl("^[+-]?([0-9]+\\.?[0-9]*|\\.[0-9]+)$", normalized)) {
    as.numeric(normalized)
  } else {
    NA_real_
  }
  if (is.na(parsed)) {
    return(list(value = NA_real_, flag = if (nzchar(flag)) flag else paste0("non_numerik:", text)))
  }

  list(value = parsed, flag = flag)
}

.infer_number_locale <- function(cells, default = "ind") {
  id_votes <- 0L
  en_votes <- 0L
  for (cell in cells) {
    txt <- gsub("[^0-9.,]", "", as.character(cell))
    if (!grepl("^[0-9][0-9.,]*[0-9]$", txt)) next
    has_dot <- grepl(".", txt, fixed = TRUE)
    has_comma <- grepl(",", txt, fixed = TRUE)
    if (has_dot && has_comma) {
      last_dot <- max(gregexpr(".", txt, fixed = TRUE)[[1]])
      last_comma <- max(gregexpr(",", txt, fixed = TRUE)[[1]])
      if (last_comma > last_dot) id_votes <- id_votes + 1L else en_votes <- en_votes + 1L
    } else if (has_comma) {
      if (grepl("^\\d{1,3}(?:,\\d{3}){2,}$", txt, perl = TRUE)) {
        en_votes <- en_votes + 1L
      } else if (nchar(sub("^.*,", "", txt)) != 3L) {
        id_votes <- id_votes + 1L
      }
    } else if (has_dot) {
      if (grepl("^\\d{1,3}(?:\\.\\d{3}){2,}$", txt, perl = TRUE)) {
        id_votes <- id_votes + 1L
      } else if (nchar(sub("^.*\\.", "", txt)) != 3L) {
        en_votes <- en_votes + 1L
      }
    }
  }
  if (id_votes > en_votes) return("ind")
  if (en_votes > id_votes) return("eng")
  default
}
