# Parser dynamic table & static HTML table BPS (paritas 1:1 dengan Python bpstidy)

.clean_label <- function(val) {
  if (is.null(val) || length(val) == 0L || is.na(val[[1]])) return("")
  raw <- as.character(val[[1]])
  if (!nzchar(raw)) return("")
  if (grepl("<[^>]+>|&[a-zA-Z0-9#]+;", raw)) {
    doc <- tryCatch(
      xml2::read_html(paste0("<div>", raw, "</div>"), encoding = "UTF-8"),
      error = function(e) NULL
    )
    if (!is.null(doc)) {
      raw <- xml2::xml_text(doc)
    } else {
      raw <- gsub("<[^>]+>", "", raw)
    }
  }
  trimws(gsub("[[:space:]]+", " ", raw))
}

.extract_year <- function(text) {
  if (is.null(text) || length(text) == 0L || is.na(text[[1]])) return(NULL)
  m <- regmatches(as.character(text[[1]]), regexpr("(19[0-9]{2}|20[0-9]{2})", as.character(text[[1]])))
  if (length(m) == 1L && nzchar(m)) m else NULL
}

#' Pivot a tidy BPS tibble to wide cross-tabulation format
#'
#' @param tbl A tidy tibble produced by [bps_parse_dynamic()] or [bps_parse_static()].
#' @return A wide `tibble` with preserved `citation` and `warnings` attributes.
#' @export
#' @examples
#' payload <- jsonlite::fromJSON(
#'   system.file("extdata", "fixtures", "dynamic_annual.json", package = "bpstidy"),
#'   simplifyVector = FALSE
#' )
#' tbl <- bps_parse_dynamic(payload, "0000", "Indonesia")
#' bps_pivot_wide(tbl)
bps_pivot_wide <- function(tbl) {
  index_cols <- c("domain_code", "domain_name", "var_id", "var_label", "vervar", "turvar", "unit")
  if (nrow(tbl) == 0L) {
    out <- tbl[, index_cols, drop = FALSE]
    attr(out, "citation") <- attr(tbl, "citation")
    return(out)
  }

  col_names <- ifelse(
    nzchar(tbl$period) & tolower(tbl$period) != "tahun",
    paste0(tbl$year, "_", tbl$period),
    tbl$year
  )
  col_names[!nzchar(col_names)] <- "value"
  unique_cols <- unique(col_names)

  key_vec <- apply(tbl[, index_cols, drop = FALSE], 1L, paste, collapse = "\x1f")
  unique_keys <- unique(key_vec)
  first_idx <- match(unique_keys, key_vec)

  out <- tbl[first_idx, index_cols, drop = FALSE]
  for (cname in unique_cols) {
    out[[cname]] <- NA_real_
  }
  for (i in seq_len(nrow(tbl))) {
    row_pos <- match(key_vec[[i]], unique_keys)
    out[[col_names[[i]]]][[row_pos]] <- tbl$value[[i]]
  }

  out <- tibble::as_tibble(out)
  attr(out, "citation") <- attr(tbl, "citation")
  attr(out, "warnings") <- attr(tbl, "warnings")
  out
}

#' Parse a BPS dynamic table (`model/data`) JSON payload into a tidy tibble
#'
#' @param payload Parsed JSON list from Web API BPS `/list/model/data/`.
#' @param domain_code Four-digit BPS regional domain code.
#' @param domain_name Optional regional domain name.
#' @param source_url Source endpoint URL without API key.
#' @param format Output format: `"long"` (default tidy panel) or `"wide"`.
#' @param locale Locale hint (`"ind"` or `"eng"`).
#' @param accessed_on Access date (`Date`). Defaults to `Sys.Date()`.
#' @return A `tibble` with `citation` and `warnings` attributes.
#' @export
#' @examples
#' payload <- jsonlite::fromJSON(
#'   system.file("extdata", "fixtures", "dynamic_annual.json", package = "bpstidy"),
#'   simplifyVector = FALSE
#' )
#' tbl <- bps_parse_dynamic(payload, "0000", "Indonesia")
#' head(tbl)
#' attr(tbl, "citation")$apa7
bps_parse_dynamic <- function(
  payload,
  domain_code,
  domain_name = "",
  source_url = "https://webapi.bps.go.id/",
  format = c("long", "wide"),
  locale = "ind",
  accessed_on = Sys.Date()
) {
  format <- match.arg(format)
  var_list <- payload$var
  if (is.null(var_list) || length(var_list) == 0L) {
    stop("Payload dynamic table tidak memiliki metadata 'var'.", call. = FALSE)
  }

  vervar_list <- payload$vervar %||% list()
  turvar_list <- payload$turvar
  if (is.null(turvar_list) || length(turvar_list) == 0L) {
    turvar_list <- list(list(val = 0, label = "Tidak Ada"))
  }
  tahun_list <- payload$tahun %||% list()
  turtahun_list <- payload$turtahun
  if (is.null(turtahun_list) || length(turtahun_list) == 0L) {
    turtahun_list <- list(list(val = 0, label = "Tahun"))
  }
  datacontent <- payload$datacontent %||% list()

  primary_var <- var_list[[1]]
  title <- .clean_label(primary_var$label)
  primary_var_id <- as.character(primary_var$val)
  methodology_note <- .clean_label(primary_var$note)
  pub_year <- .extract_year(payload$last_update)

  n_cap <- length(datacontent)
  domain_code_v <- character(n_cap)
  domain_name_v <- character(n_cap)
  var_id_v <- character(n_cap)
  var_label_v <- character(n_cap)
  vervar_v <- character(n_cap)
  turvar_v <- character(n_cap)
  year_v <- character(n_cap)
  period_v <- character(n_cap)
  value_v <- numeric(n_cap)
  unit_v <- character(n_cap)
  flag_v <- character(n_cap)

  idx <- 0L
  dc_names <- names(datacontent)
  dc_env <- new.env(hash = TRUE, parent = emptyenv())
  for (k in dc_names) {
    assign(k, datacontent[[k]], envir = dc_env)
  }

  for (var_item in var_list) {
    v_val <- as.character(var_item$val)
    v_lbl <- .clean_label(var_item$label)
    v_unit <- .clean_label(var_item$unit)

    for (ver_item in vervar_list) {
      ver_val <- as.character(ver_item$val)
      ver_lbl <- .clean_label(ver_item$label)

      for (tur_item in turvar_list) {
        tur_val <- as.character(tur_item$val)
        tur_lbl <- .clean_label(tur_item$label)
        if (tolower(tur_lbl) %in% c("tidak ada", "none")) tur_lbl <- ""

        for (th_item in tahun_list) {
          th_val <- as.character(th_item$val)
          th_lbl <- .clean_label(th_item$label)

          for (tt_item in turtahun_list) {
            tt_val <- as.character(tt_item$val)
            tt_lbl <- .clean_label(tt_item$label)

            ckey <- paste0(ver_val, v_val, tur_val, th_val, tt_val)
            if (!exists(ckey, envir = dc_env, inherits = FALSE)) next

            cleaned <- bps_clean_value(get(ckey, envir = dc_env, inherits = FALSE), locale = locale)
            idx <- idx + 1L
            domain_code_v[[idx]] <- as.character(domain_code)
            domain_name_v[[idx]] <- domain_name
            var_id_v[[idx]] <- v_val
            var_label_v[[idx]] <- v_lbl
            vervar_v[[idx]] <- ver_lbl
            turvar_v[[idx]] <- tur_lbl
            year_v[[idx]] <- th_lbl
            period_v[[idx]] <- tt_lbl
            value_v[[idx]] <- cleaned$value
            unit_v[[idx]] <- v_unit
            flag_v[[idx]] <- cleaned$flag
          }
        }
      }
    }
  }

  keep <- seq_len(idx)
  tbl <- tibble::tibble(
    domain_code = domain_code_v[keep],
    domain_name = domain_name_v[keep],
    var_id = var_id_v[keep],
    var_label = var_label_v[keep],
    vervar = vervar_v[keep],
    turvar = turvar_v[keep],
    year = year_v[keep],
    period = period_v[keep],
    value = value_v[keep],
    unit = unit_v[keep],
    flag = flag_v[keep]
  )

  attr(tbl, "citation") <- bps_build_citation(
    title = title,
    source_id = primary_var_id,
    domain_code = as.character(domain_code),
    domain_name = domain_name,
    source_url = source_url,
    published_year = pub_year,
    methodology_note = methodology_note,
    accessed_on = accessed_on
  )
  warns <- character(0)
  if (idx == 0L) {
    warns <- "Tidak ada nilai yang cocok dengan kombinasi vervar/tahun yang diminta."
  } else if (idx < length(datacontent)) {
    warns <- sprintf(
      paste0(
        "%d nilai di datacontent tidak terpetakan ke metadata vervar/turvar/tahun; ",
        "cek apakah format respons BPS berubah."
      ),
      length(datacontent) - idx
    )
  }
  attr(tbl, "warnings") <- warns

  if (identical(format, "wide")) {
    return(bps_pivot_wide(tbl))
  }
  tbl
}

.bps_max_span <- 1000L # cegah ledakan memori dari rowspan/colspan rusak

.safe_span <- function(attr_val) {
  if (is.na(attr_val) || !nzchar(attr_val)) return(1L)
  v <- suppressWarnings(as.integer(attr_val))
  if (is.na(v) || v < 1L) 1L else min(v, .bps_max_span)
}

.is_value_like <- function(cell) {
  txt <- trimws(cell)
  if (!nzchar(txt)) return(FALSE)
  if (tolower(txt) %in% .bps_missing_tokens) return(TRUE)
  !is.na(bps_clean_value(txt)$value)
}

.is_banner_row <- function(row) {
  non_empty <- trimws(row[nzchar(trimws(row))])
  if (length(non_empty) == 0L) return(TRUE)
  length(unique(non_empty)) == 1L && length(non_empty) <= 2L
}

.extract_html_table_grid <- function(table_html) {
  if (!nzchar(trimws(table_html)) || !grepl("<table", table_html, ignore.case = TRUE)) {
    return(list(headers = list(), body = list(), footnotes = character(0)))
  }

  table_html <- gsub("<br\\s*/?>", " ", table_html, ignore.case = TRUE, perl = TRUE)
  doc <- xml2::read_html(table_html, encoding = "UTF-8")
  tbl_node <- xml2::xml_find_first(doc, ".//table")
  if (inherits(tbl_node, "xml_missing")) {
    return(list(headers = list(), body = list(), footnotes = character(0)))
  }

  tr_nodes <- xml2::xml_find_all(tbl_node, ".//tr")
  raw_rows <- list()
  header_indices <- integer(0)

  for (tr in tr_nodes) {
    cells <- xml2::xml_find_all(tr, "./th | ./td")
    if (length(cells) == 0L) next
    in_thead <- length(xml2::xml_find_all(tr, "ancestor::thead")) > 0L
    row_cells <- lapply(cells, function(cell) {
      list(
        text = trimws(gsub("[[:space:]]+", " ", xml2::xml_text(cell))),
        rowspan = .safe_span(xml2::xml_attr(cell, "rowspan")),
        colspan = .safe_span(xml2::xml_attr(cell, "colspan")),
        is_th = tolower(xml2::xml_name(cell)) == "th" || in_thead
      )
    })
    row_idx <- length(raw_rows) + 1L
    if (in_thead || all(vapply(row_cells, `[[`, logical(1), "is_th"))) {
      header_indices <- c(header_indices, row_idx)
    }
    raw_rows[[row_idx]] <- row_cells
  }

  if (length(raw_rows) == 0L) {
    return(list(headers = list(), body = list(), footnotes = character(0)))
  }

  grid <- list()
  max_width <- 0L
  for (r_idx in seq_along(raw_rows)) {
    while (length(grid) < r_idx) grid[[length(grid) + 1L]] <- character(0)
    row <- raw_rows[[r_idx]]
    row_span_sum <- sum(vapply(row, `[[`, integer(1), "colspan"))
    existing_filled <- sum(!is.na(grid[[r_idx]]))
    if (
      existing_filled > 0L &&
        max_width > 0L &&
        (existing_filled + row_span_sum > max_width) &&
        row_span_sum >= max_width
    ) {
      grid[[r_idx]] <- character(0)
    }

    c_idx <- 1L
    for (cell in row) {
      while (c_idx <= length(grid[[r_idx]]) && !is.na(grid[[r_idx]][[c_idx]])) {
        c_idx <- c_idx + 1L
      }
      for (dr in seq_len(cell$rowspan) - 1L) {
        tr_i <- r_idx + dr
        while (length(grid) < tr_i) grid[[length(grid) + 1L]] <- character(0)
        need_len <- c_idx + cell$colspan - 1L
        if (length(grid[[tr_i]]) < need_len) {
          length(grid[[tr_i]]) <- need_len
        }
        for (dc in seq_len(cell$colspan) - 1L) {
          grid[[tr_i]][[c_idx + dc]] <- cell$text
        }
      }
      c_idx <- c_idx + cell$colspan
    }
    max_width <- max(max_width, length(grid[[r_idx]]))
  }

  width <- max(vapply(grid, length, integer(1)))
  rows <- lapply(grid, function(r) {
    out <- rep("", width)
    if (length(r) > 0L) {
      non_na <- !is.na(r)
      out[which(non_na)] <- r[non_na]
    }
    out
  })

  if (length(header_indices) > 0L) {
    last_h <- max(header_indices)
    body_part <- if (last_h < length(rows)) rows[(last_h + 1L):length(rows)] else list()
    return(list(headers = rows[seq_len(last_h)], body = body_part, footnotes = character(0)))
  }

  # Deteksi section HTML export Excel BPS
  first_data <- NA_integer_
  for (i in seq_along(rows)) {
    r <- rows[[i]]
    if (!nzchar(trimws(r[[1]]))) next
    hits <- sum(vapply(r[-1], .is_value_like, logical(1)))
    if (hits >= 2L || (length(r) == 2L && hits == 1L)) {
      first_data <- i
      break
    }
  }

  if (is.na(first_data) || first_data == 1L) {
    body_part <- if (length(rows) > 1L) rows[-1] else list()
    return(list(headers = rows[1], body = body_part, footnotes = character(0)))
  }

  cand_h <- Filter(function(r) !.is_banner_row(r), rows[seq_len(first_data - 1L)])
  headers <- if (length(cand_h) > 0L) cand_h else rows[first_data - 1L]

  fn_prefixes <- c("keterangan", "catatan", "sumber", "note", "source")
  body <- list()
  footnotes <- character(0)
  in_fn <- FALSE
  for (r in rows[first_data:length(rows)]) {
    first_c <- trimws(r[[1]])
    rest_ne <- trimws(r[-1][nzchar(trimws(r[-1]))])
    if (!nzchar(first_c) && length(rest_ne) == 0L) next
    if (length(rest_ne) == 0L) {
      if (in_fn || any(startsWith(tolower(first_c), fn_prefixes))) {
        in_fn <- TRUE
        footnotes <- c(footnotes, first_c)
      }
      next
    }
    if (in_fn) {
      footnotes <- c(footnotes, paste(c(first_c, rest_ne), collapse = " "))
      next
    }
    body[[length(body) + 1L]] <- r
  }

  list(headers = headers, body = body, footnotes = footnotes)
}

.split_header_parts <- function(headers, col_idx) {
  parts <- character(0)
  for (hrow in headers) {
    cell <- trimws(hrow[[col_idx]])
    if (nzchar(cell) && (length(parts) == 0L || parts[[length(parts)]] != cell)) {
      parts <- c(parts, cell)
    }
  }
  if (length(parts) == 0L) return(list(turvar = "", year = ""))

  year <- ""
  tur_parts <- character(0)
  for (p in parts) {
    if (grepl("^(19[0-9]{2}|20[0-9]{2})$", p)) {
      year <- p
    } else {
      tur_parts <- c(tur_parts, p)
    }
  }
  list(turvar = paste(tur_parts, collapse = " - "), year = year)
}

#' Parse a BPS static HTML table (`view/model/statictable`) JSON payload
#'
#' @param payload Parsed JSON list from Web API BPS `/view/model/statictable/`.
#' @param domain_code Four-digit BPS regional domain code.
#' @param domain_name Optional regional domain name.
#' @param source_url Source endpoint URL without API key.
#' @param format Output format: `"long"` (default) or `"wide"`.
#' @param raw Logical; if `TRUE`, return raw unparsed table grid.
#' @param locale Locale hint (`"ind"` or `"eng"`).
#' @param accessed_on Access date (`Date`). Defaults to `Sys.Date()`.
#' @return A `tibble` with `citation` and `warnings` attributes.
#' @export
#' @examples
#' payload <- jsonlite::fromJSON(
#'   system.file("extdata", "fixtures", "static_html_table.json", package = "bpstidy"),
#'   simplifyVector = FALSE
#' )
#' tbl <- bps_parse_static(payload, "0000", "Indonesia")
#' head(tbl)
bps_parse_static <- function(
  payload,
  domain_code,
  domain_name = "",
  source_url = "https://webapi.bps.go.id/",
  format = c("long", "wide"),
  raw = FALSE,
  locale = "ind",
  accessed_on = Sys.Date()
) {
  format <- match.arg(format)
  data <- payload$data
  if (!is.list(data)) {
    stop("Payload static table tidak memiliki objek 'data'.", call. = FALSE)
  }

  table_id <- as.character(data$table_id %||% "")
  title <- .clean_label(data$title)
  pub_year <- .extract_year(data$updt_date)

  table_html <- as.character(data$table %||% "")
  if (grepl("&lt;table", table_html, ignore.case = TRUE)) {
    table_html <- xml2::xml_text(xml2::read_html(paste0("<x>", table_html, "</x>"), encoding = "UTF-8"))
  }

  parsed <- .extract_html_table_grid(table_html)
  headers <- parsed$headers
  body <- parsed$body
  footnotes <- parsed$footnotes

  cit <- bps_build_citation(
    title = title,
    source_id = paste0("static:", table_id),
    domain_code = as.character(domain_code),
    domain_name = domain_name,
    source_url = source_url,
    published_year = pub_year,
    methodology_note = paste(footnotes, collapse = "; "),
    accessed_on = accessed_on
  )

  if (isTRUE(raw) || length(headers) == 0L || length(body) == 0L || length(headers[[1]]) < 2L) {
    all_rows <- c(headers, body)
    warns <- if (!isTRUE(raw)) {
      "Layout HTML statictable tidak standar; dikembalikan dalam mode fallback raw."
    } else {
      character(0)
    }
    if (length(all_rows) == 0L) {
      out <- tibble::tibble()
    } else {
      mat <- do.call(rbind, all_rows)
      colnames(mat) <- paste0("col_", seq_len(ncol(mat)))
      out <- tibble::as_tibble(mat)
    }
    attr(out, "citation") <- cit
    attr(out, "warnings") <- warns
    return(out)
  }

  n_cols <- length(headers[[1]])
  value_cells <- unlist(lapply(body, function(r) r[2:n_cols]), use.names = FALSE)
  table_locale <- .infer_number_locale(value_cells, default = locale)
  warns <- character(0)
  if (!identical(table_locale, locale)) {
    warns <- sprintf(
      "Format angka tabel terdeteksi '%s' (berbeda dari lang='%s'); nilai dibaca dengan konvensi '%s'.",
      table_locale, locale, table_locale
    )
  }
  rows_out <- list()
  for (row in body) {
    vervar <- trimws(row[[1]])
    if (!nzchar(vervar)) next
    if (!any(nzchar(trimws(row[2:n_cols])))) next # baris judul kelompok tanpa nilai
    for (c_idx in 2:n_cols) {
      hp <- .split_header_parts(headers, c_idx)
      if (!nzchar(hp$turvar) && !nzchar(hp$year) && !nzchar(trimws(row[[c_idx]]))) next
      cl <- bps_clean_value(row[[c_idx]], locale = table_locale)
      rows_out[[length(rows_out) + 1L]] <- list(
        domain_code = as.character(domain_code),
        domain_name = domain_name,
        var_id = paste0("static:", table_id),
        var_label = title,
        vervar = vervar,
        turvar = hp$turvar,
        year = hp$year,
        period = "",
        value = cl$value,
        unit = "",
        flag = cl$flag
      )
    }
  }

  tbl <- tibble::tibble(
    domain_code = vapply(rows_out, `[[`, character(1), "domain_code"),
    domain_name = vapply(rows_out, `[[`, character(1), "domain_name"),
    var_id = vapply(rows_out, `[[`, character(1), "var_id"),
    var_label = vapply(rows_out, `[[`, character(1), "var_label"),
    vervar = vapply(rows_out, `[[`, character(1), "vervar"),
    turvar = vapply(rows_out, `[[`, character(1), "turvar"),
    year = vapply(rows_out, `[[`, character(1), "year"),
    period = vapply(rows_out, `[[`, character(1), "period"),
    value = vapply(rows_out, `[[`, numeric(1), "value"),
    unit = vapply(rows_out, `[[`, character(1), "unit"),
    flag = vapply(rows_out, `[[`, character(1), "flag")
  )
  attr(tbl, "citation") <- cit
  attr(tbl, "warnings") <- warns

  if (identical(format, "wide")) {
    return(bps_pivot_wide(tbl))
  }
  tbl
}

`%||%` <- function(x, y) if (is.null(x)) y else x
