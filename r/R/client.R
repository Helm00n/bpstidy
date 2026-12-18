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

.bps_segment_rules <- c(
  domain = "^[0-9]{4}$",
  var_id = "^[0-9]+$",
  table_id = "^[A-Za-z0-9=_-]+$",
  subject_id = "^[0-9]+$",
  th = "^[0-9:;,]+$",
  type = "^(all|prov|kab|kabbyprov)$",
  lang = "^(ind|eng)$"
)

.bps_check_segment <- function(name, value) {
  txt <- trimws(as.character(value))
  if (length(txt) != 1L || !grepl(.bps_segment_rules[[name]], txt)) {
    stop(sprintf("Parameter %s = '%s' tidak valid untuk Web API BPS.", name, paste(txt, collapse = ",")),
      call. = FALSE
    )
  }
  txt
}

.bps_parse_body <- function(body_txt, url_masked) {
  tryCatch(
    jsonlite::fromJSON(body_txt, simplifyVector = FALSE),
    error = function(e) {
      stop("Respons bukan JSON valid dari ", url_masked,
        " (server BPS mungkin sedang maintenance; coba lagi nanti).",
        call. = FALSE
      )
    }
  )
}

.bps_format_domain_label <- function(domain_id, domain_name, domain_url = "") {
  nm <- trimws(as.character(domain_name %||% ""))
  if (identical(domain_id, "0000")) return("Indonesia")
  if (!nzchar(nm)) return("")
  if (endsWith(domain_id, "00")) return(paste("Provinsi", nm))
  if (grepl("kota.bps.go.id", tolower(domain_url %||% ""), fixed = TRUE)) return(paste("Kota", nm))
  paste("Kabupaten", nm)
}

.bps_resolve_domain_name <- function(domain, api_key = NULL, use_cache = TRUE) {
  if (identical(domain, "0000")) return("Indonesia")
  doms <- tryCatch(
    bps_domains("all", api_key = api_key, use_cache = use_cache),
    error = function(e) NULL
  )
  if (is.null(doms) || nrow(doms) == 0L || !"domain_id" %in% names(doms)) return("")
  hit <- doms[doms$domain_id == domain, , drop = FALSE]
  if (nrow(hit) == 0L) return("")
  url <- if ("domain_url" %in% names(hit)) hit$domain_url[[1]] else ""
  .bps_format_domain_label(domain, hit$domain_name[[1]], url)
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
    if (!is.null(cached)) return(.bps_parse_body(cached, cache_key))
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
    retry_on_failure = TRUE,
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

  payload <- .bps_parse_body(body_txt, .bps_mask_secret(full_url, key))
  if (!identical(payload$status, "OK")) {
    msg <- .bps_mask_secret(as.character(payload$message %||% "Unknown API error"), key)
    stop("Web API BPS mengembalikan status gagal: ", msg, call. = FALSE)
  }

  if (isTRUE(use_cache)) {
    .bps_cache_set(cache_key, body_txt, cache_dir = cache_dir, ttl_seconds = cache_ttl)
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
#' @examples
#' \dontrun{
#' # Requires a free BPS API key: Sys.setenv(BPS_API_KEY = "<YOUR_KEY>")
#' prov <- bps_domains("prov", query = "jawa")
#' head(prov)
#' }
bps_domains <- function(type = "all", query = NULL, api_key = NULL, use_cache = TRUE) {
  type <- .bps_check_segment("type", type)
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
#' @examples
#' \dontrun{
#' # Requires a free BPS API key: Sys.setenv(BPS_API_KEY = "<YOUR_KEY>")
#' subj <- bps_subjects("0000", max_pages = 1)
#' head(subj)
#' }
bps_subjects <- function(domain = "0000", lang = "ind", max_pages = NULL, api_key = NULL, use_cache = TRUE) {
  domain <- .bps_check_segment("domain", domain)
  lang <- .bps_check_segment("lang", lang)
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
#' @examples
#' \dontrun{
#' # Requires a free BPS API key: Sys.setenv(BPS_API_KEY = "<YOUR_KEY>")
#' vars <- bps_variables("0000", keyword = "kemiskinan", max_pages = 1)
#' head(vars)
#' }
bps_variables <- function(
  domain = "0000",
  subject_id = NULL,
  keyword = NULL,
  lang = "ind",
  max_pages = NULL,
  api_key = NULL,
  use_cache = TRUE
) {
  domain <- .bps_check_segment("domain", domain)
  lang <- .bps_check_segment("lang", lang)
  segs <- c(paste0("list/model/var/lang/", lang, "/domain/", domain))
  if (!is.null(subject_id)) segs <- c(segs, paste0("subject/", .bps_check_segment("subject_id", subject_id)))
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
#' @examples
#' \dontrun{
#' # Requires a free BPS API key: Sys.setenv(BPS_API_KEY = "<YOUR_KEY>")
#' tabs <- bps_static_tables("0000", keyword = "penduduk", max_pages = 1)
#' head(tabs)
#' }
bps_static_tables <- function(
  domain = "0000",
  keyword = NULL,
  lang = "ind",
  max_pages = NULL,
  api_key = NULL,
  use_cache = TRUE
) {
  domain <- .bps_check_segment("domain", domain)
  lang <- .bps_check_segment("lang", lang)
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
#' @examples
#' \dontrun{
#' # Requires a free BPS API key: Sys.setenv(BPS_API_KEY = "<YOUR_KEY>")
#' bps_years("0000", 195)
#' }
bps_years <- function(domain, var_id, lang = "ind", max_pages = NULL, api_key = NULL, use_cache = TRUE) {
  domain <- .bps_check_segment("domain", domain)
  var_id <- .bps_check_segment("var_id", var_id)
  lang <- .bps_check_segment("lang", lang)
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
#' @examples
#' \dontrun{
#' # Requires a free BPS API key: Sys.setenv(BPS_API_KEY = "<YOUR_KEY>")
#' poverty <- bps_dynamic("0000", 195, years = "2023:2024")
#' head(poverty)
#' attr(poverty, "citation")$apa7
#' }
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
  domain <- .bps_check_segment("domain", domain)
  var_id <- .bps_check_segment("var_id", var_id)
  lang <- .bps_check_segment("lang", lang)
  resolved_th <- if (!is.null(th) && nzchar(trimws(as.character(th)))) {
    .bps_check_segment("th", th)
  } else {
    yr_tbl <- bps_years(domain, var_id, lang = lang, api_key = api_key, use_cache = use_cache)
    if (nrow(yr_tbl) == 0L) stop("Tidak ditemukan daftar tahun (`th`) untuk variabel ini.", call. = FALSE)
    label_col <- if ("th" %in% names(yr_tbl)) yr_tbl$th else yr_tbl$tahun
    if (is.null(label_col)) stop("Respons daftar tahun BPS tidak memiliki kolom `th`/`tahun`.", call. = FALSE)
    if (is.null(years)) {
      paste(yr_tbl$th_id, collapse = ";")
    } else {
      req_yrs <- trimws(.expand_years_r(years))
      matched <- yr_tbl$th_id[label_col %in% req_yrs]
      if (length(matched) == 0L) {
        stop("Tahun yang diminta tidak tersedia. Tersedia: ", paste(sort(label_col), collapse = ", "),
          call. = FALSE
        )
      }
      paste(matched, collapse = ";")
    }
  }

  path <- paste0("list/model/data/lang/", lang, "/domain/", domain, "/var/", var_id, "/th/", resolved_th)
  payload <- .bps_request_json(path, api_key = api_key, use_cache = use_cache)
  dname <- domain_name %||% .bps_resolve_domain_name(domain, api_key = api_key, use_cache = use_cache)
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
#' @examples
#' \dontrun{
#' # Requires a free BPS API key: Sys.setenv(BPS_API_KEY = "<YOUR_KEY>")
#' tbl <- bps_static("0000", 2264)
#' head(tbl)
#' }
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
  domain <- .bps_check_segment("domain", domain)
  table_id <- .bps_check_segment("table_id", table_id)
  lang <- .bps_check_segment("lang", lang)
  path <- paste0("view/model/statictable/lang/", lang, "/domain/", domain, "/id/", table_id)
  payload <- .bps_request_json(path, api_key = api_key, use_cache = use_cache)
  dname <- domain_name %||% .bps_resolve_domain_name(domain, api_key = api_key, use_cache = use_cache)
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
