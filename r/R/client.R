# HTTP client tahan banting untuk Web API BPS v1 (httr2 + SQLite cache + rate-limit + auto-th)

.bps_base_url <- "https://webapi.bps.go.id/v1/api"

.bps_resolve_key <- function(api_key = NULL) {
  key <- if (is.null(api_key)) Sys.getenv("BPS_API_KEY", unset = "") else as.character(api_key)
  key <- trimws(key)
  if (!nzchar(key)) {
    stop(
      "BPS_API_KEY tidak ditemukan. Daftar di https://webapi.bps.go.id/developer/ ",
      "lalu jalankan Sys.setenv(BPS_API_KEY = '<KEY_ANDA>').",
      call. = FALSE
    )
  }
  key
}

.bps_mask_secret <- function(text, api_key) {
  masked <- gsub("(/key/)([^/?#]+)", "\\1REDACTED", text, perl = TRUE)
  if (nzchar(api_key)) {
    masked <- gsub(api_key, "REDACTED", masked, fixed = TRUE)
  }
  masked
}

.bps_request_json <- function(
  path_without_key,
  api_key = NULL,
  use_cache = TRUE,
  cache_dir = NULL,
  cache_ttl = 86400,
  rate_limit_per_sec = 2
) {
  key <- .bps_resolve_key(api_key)
  clean_path <- gsub("^/+|/+$", "", path_without_key)
  cache_key <- paste0(.bps_base_url, "/", clean_path)

  if (isTRUE(use_cache)) {
    cached <- .bps_cache_get(cache_key, cache_dir = cache_dir, ttl_seconds = cache_ttl)
    if (!is.null(cached)) return(cached)
  }

  full_url <- paste0(.bps_base_url, "/", clean_path, "/key/", key, "/")
  req <- httr2::request(full_url)
  req <- httr2::req_timeout(req, 30)
  if (rate_limit_per_sec > 0) {
    req <- httr2::req_throttle(req, rate = rate_limit_per_sec)
  }
  req <- httr2::req_retry(
    req,
    max_tries = 4L,
    is_transient = function(resp) httr2::resp_status(resp) %in% c(429L, 500L, 502L, 503L, 504L)
  )
  req <- httr2::req_error(req, is_error = function(resp) FALSE)

  resp <- tryCatch(
    httr2::req_perform(req),
    error = function(e) {
      stop("Gagal menghubungi Web API BPS: ", .bps_mask_secret(conditionMessage(e), key), call. = FALSE)
    }
  )

  status <- httr2::resp_status(resp)
  body_txt <- httr2::resp_body_string(resp)
  if (status >= 400L) {
    detail <- .bps_mask_secret(substr(trimws(body_txt), 1L, 200L), key)
    stop(
      sprintf("HTTP %d saat mengakses %s (%s)", status, .bps_mask_secret(full_url, key), detail),
      call. = FALSE
    )
  }

  payload <- jsonlite::fromJSON(body_txt, simplifyVector = FALSE)
  if (!identical(payload$status, "OK")) {
    msg <- .bps_mask_secret(as.character(payload$message %||% "Unknown API error"), key)
    stop("Web API BPS mengembalikan status gagal: ", msg, call. = FALSE)
  }

  if (isTRUE(use_cache)) {
    .bps_cache_set(cache_key, payload, cache_dir = cache_dir, ttl_seconds = cache_ttl)
  }
  payload
}

.bps_collect_paginated <- function(path_template, api_key = NULL, max_pages = NULL, use_cache = TRUE) {
  items <- list()
  page <- 1L
  repeat {
    path <- sprintf(path_template, page)
    payload <- .bps_request_json(path, api_key = api_key, use_cache = use_cache)
    if (identical(payload$`data-availability`, "list-not-available")) break
    data <- payload$data
    if (!is.list(data) || length(data) < 2L) break
    meta <- data[[1]]
    page_items <- data[[2]]
    if (is.list(page_items)) items <- c(items, page_items)
    total_pages <- as.integer(meta$pages %||% 1L)
    if (page >= total_pages || (!is.null(max_pages) && page >= as.integer(max_pages))) break
    page <- page + 1L
  }
  items
}

.list_to_tibble <- function(items) {
  if (length(items) == 0L) return(tibble::tibble())
  all_names <- unique(unlist(lapply(items, names)))
  cols <- lapply(all_names, function(nm) {
    vapply(items, function(x) {
      v <- x[[nm]]
      if (is.null(v) || length(v) == 0L) NA_character_ else as.character(v[[1]])
    }, character(1))
  })
  names(cols) <- all_names
  tibble::as_tibble(cols)
}

#' List BPS regional domains
#'
#' @param type Domain scope (`"all"`, `"prov"`, `"kab"`).
#' @param query Optional case-insensitive filter on `domain_name` or `domain_id`.
#' @param api_key Optional BPS API key (defaults to env var `BPS_API_KEY`).
#' @param use_cache Logical; whether to use the local SQLite TTL cache.
#' @return A `tibble` of BPS regional domains.
#' @export
bps_domains <- function(type = "all", query = NULL, api_key = NULL, use_cache = TRUE) {
  payload <- .bps_request_json(paste0("domain/type/", type), api_key = api_key, use_cache = use_cache)
  items <- if (is.list(payload$data) && length(payload$data) >= 2L) payload$data[[2]] else list()
  tbl <- .list_to_tibble(items)
  if (!is.null(query) && nzchar(query) && nrow(tbl) > 0L) {
    needle <- tolower(query)
    keep <- grepl(needle, tolower(tbl$domain_name), fixed = TRUE) |
      grepl(needle, tolower(tbl$domain_id), fixed = TRUE)
    tbl <- tbl[keep, , drop = FALSE]
  }
  tbl
}

#' List BPS statistical subjects for a domain
#'
#' @param domain Four-digit BPS regional domain code (default `"0000"`).
#' @param lang Language code (`"ind"` or `"eng"`).
#' @param max_pages Optional maximum number of paginated pages to fetch.
#' @param api_key Optional BPS API key (defaults to env var `BPS_API_KEY`).
#' @param use_cache Logical; whether to use the local SQLite TTL cache.
#' @return A `tibble` of BPS subjects.
#' @export
bps_subjects <- function(domain = "0000", lang = "ind", max_pages = NULL, api_key = NULL, use_cache = TRUE) {
  tpl <- paste0("list/model/subject/lang/", lang, "/domain/", domain, "/page/%d")
  .list_to_tibble(.bps_collect_paginated(tpl, api_key = api_key, max_pages = max_pages, use_cache = use_cache))
}

#' Search or list BPS statistical variables
#'
#' @param domain Four-digit BPS regional domain code (default `"0000"`).
#' @param subject_id Optional subject ID filter.
#' @param keyword Optional search keyword.
#' @param lang Language code (`"ind"` or `"eng"`).
#' @param max_pages Optional maximum number of paginated pages to fetch.
#' @param api_key Optional BPS API key (defaults to env var `BPS_API_KEY`).
#' @param use_cache Logical; whether to use the local SQLite TTL cache.
#' @return A `tibble` of BPS variables.
#' @export
bps_variables <- function(
  domain = "0000",
  subject_id = NULL,
  keyword = NULL,
  lang = "ind",
  max_pages = NULL,
  api_key = NULL,
  use_cache = TRUE
) {
  segs <- c(paste0("list/model/var/lang/", lang, "/domain/", domain))
  if (!is.null(subject_id)) segs <- c(segs, paste0("subject/", subject_id))
  if (!is.null(keyword) && nzchar(trimws(keyword))) {
    segs <- c(segs, paste0("keyword/", utils::URLencode(trimws(keyword), reserved = TRUE)))
  }
  segs <- c(segs, "page/%d")
  tpl <- paste(segs, collapse = "/")
  .list_to_tibble(.bps_collect_paginated(tpl, api_key = api_key, max_pages = max_pages, use_cache = use_cache))
}

#' Search or list BPS static tables for a domain
#'
#' @param domain Four-digit BPS regional domain code (default `"0000"`).
#' @param keyword Optional search keyword.
#' @param lang Language code (`"ind"` or `"eng"`).
#' @param max_pages Optional maximum number of paginated pages to fetch.
#' @param api_key Optional BPS API key (defaults to env var `BPS_API_KEY`).
#' @param use_cache Logical; whether to use the local SQLite TTL cache.
#' @return A `tibble` of BPS static tables metadata.
#' @export
bps_static_tables <- function(
  domain = "0000",
  keyword = NULL,
  lang = "ind",
  max_pages = NULL,
  api_key = NULL,
  use_cache = TRUE
) {
  segs <- c(paste0("list/model/statictable/lang/", lang, "/domain/", domain))
  if (!is.null(keyword) && nzchar(trimws(keyword))) {
    segs <- c(segs, paste0("keyword/", utils::URLencode(trimws(keyword), reserved = TRUE)))
  }
  segs <- c(segs, "page/%d")
  tpl <- paste(segs, collapse = "/")
  .list_to_tibble(.bps_collect_paginated(tpl, api_key = api_key, max_pages = max_pages, use_cache = use_cache))
}

#' List available years (`th_id`) for a BPS dynamic variable
#'
#' @param domain Four-digit BPS regional domain code.
#' @param var_id BPS variable ID.
#' @param lang Language code (`"ind"` or `"eng"`).
#' @param max_pages Optional maximum number of paginated pages to fetch.
#' @param api_key Optional BPS API key (defaults to env var `BPS_API_KEY`).
#' @param use_cache Logical; whether to use the local SQLite TTL cache.
#' @return A `tibble` of available `th_id` and calendar year labels.
#' @export
bps_years <- function(domain, var_id, lang = "ind", max_pages = NULL, api_key = NULL, use_cache = TRUE) {
  tpl <- paste0("list/model/th/lang/", lang, "/domain/", domain, "/var/", var_id, "/page/%d")
  .list_to_tibble(.bps_collect_paginated(tpl, api_key = api_key, max_pages = max_pages, use_cache = use_cache))
}

.expand_years_r <- function(years) {
  if (is.numeric(years)) return(as.character(as.integer(years)))
  txt <- trimws(as.character(years))
  if (length(txt) == 1L && grepl(":", txt, fixed = TRUE)) {
    pts <- as.integer(strsplit(txt, ":", fixed = TRUE)[[1]])
    return(as.character(seq(min(pts), max(pts))))
  }
  unlist(strsplit(txt, "[,;]+"))
}

#' Fetch and parse a BPS dynamic table into a tidy or wide tibble
#'
#' @param domain Four-digit BPS regional domain code (e.g. `"0000"`).
#' @param var_id BPS variable ID.
#' @param th Optional internal BPS year ID expression (e.g. `"123:125"`).
#' @param years Optional calendar years (e.g. `"2023:2025"` or `c(2023, 2024)`).
#'   When both `th` and `years` are `NULL`, all available years are fetched automatically.
#' @param lang Language code (`"ind"` or `"eng"`).
#' @param format Output format: `"long"` (default) or `"wide"`.
#' @param domain_name Optional regional name for metadata and citation.
#' @param api_key Optional BPS API key (defaults to env var `BPS_API_KEY`).
#' @param use_cache Logical; whether to use the local SQLite TTL cache.
#' @return A `tibble` with `citation` and `warnings` attributes.
#' @export
bps_dynamic <- function(
  domain,
  var_id,
  th = NULL,
  years = NULL,
  lang = "ind",
  format = c("long", "wide"),
  domain_name = NULL,
  api_key = NULL,
  use_cache = TRUE
) {
  format <- match.arg(format)
  resolved_th <- if (!is.null(th) && nzchar(trimws(as.character(th)))) {
    trimws(as.character(th))
  } else {
    yr_tbl <- bps_years(domain, var_id, lang = lang, api_key = api_key, use_cache = use_cache)
    if (nrow(yr_tbl) == 0L) stop("Tidak ditemukan daftar tahun (`th`) untuk variabel ini.", call. = FALSE)
    label_col <- if ("th" %in% names(yr_tbl)) yr_tbl$th else yr_tbl$tahun
    if (is.null(years)) {
      paste(yr_tbl$th_id, collapse = ";")
    } else {
      req_yrs <- trimws(.expand_years_r(years))
      matched <- yr_tbl$th_id[label_col %in% req_yrs]
      if (length(matched) == 0L) stop("Tahun yang diminta tidak tersedia.", call. = FALSE)
      paste(matched, collapse = ";")
    }
  }

  path <- paste0("list/model/data/lang/", lang, "/domain/", domain, "/var/", var_id, "/th/", resolved_th)
  payload <- .bps_request_json(path, api_key = api_key, use_cache = use_cache)
  dname <- if (!is.null(domain_name)) domain_name else if (as.character(domain) == "0000") "Indonesia" else ""
  bps_parse_dynamic(
    payload,
    domain_code = as.character(domain),
    domain_name = dname,
    source_url = paste0(.bps_base_url, "/", path),
    format = format,
    locale = lang
  )
}

#' Fetch and parse a BPS static HTML table into a tidy or wide tibble
#'
#' @param domain Four-digit BPS regional domain code.
#' @param table_id BPS static table ID.
#' @param lang Language code (`"ind"` or `"eng"`).
#' @param format Output format: `"long"` (default) or `"wide"`.
#' @param raw Logical; if `TRUE`, return raw unparsed table grid.
#' @param domain_name Optional regional name for metadata and citation.
#' @param api_key Optional BPS API key (defaults to env var `BPS_API_KEY`).
#' @param use_cache Logical; whether to use the local SQLite TTL cache.
#' @return A `tibble` with `citation` and `warnings` attributes.
#' @export
bps_static <- function(
  domain,
  table_id,
  lang = "ind",
  format = c("long", "wide"),
  raw = FALSE,
  domain_name = NULL,
  api_key = NULL,
  use_cache = TRUE
) {
  format <- match.arg(format)
  path <- paste0("view/model/statictable/lang/", lang, "/domain/", domain, "/id/", table_id)
  payload <- .bps_request_json(path, api_key = api_key, use_cache = use_cache)
  dname <- if (!is.null(domain_name)) domain_name else if (as.character(domain) == "0000") "Indonesia" else ""
  bps_parse_static(
    payload,
    domain_code = as.character(domain),
    domain_name = dname,
    source_url = paste0(.bps_base_url, "/", path),
    format = format,
    raw = raw,
    locale = lang
  )
}
