# SQLite TTL disk cache untuk bpstidy R (tanpa menyimpan API key).
# Menyimpan teks respons mentah agar angka tidak berubah saat dibaca ulang dari cache.

.bps_cache_dir <- function(cache_dir = NULL) {
  if (!is.null(cache_dir)) return(cache_dir)
  getOption("bpstidy.cache_dir", tools::R_user_dir("bpstidy", which = "cache"))
}

.bps_cache_path <- function(cache_dir = NULL) {
  dir_path <- .bps_cache_dir(cache_dir)
  if (!dir.exists(dir_path)) {
    dir.create(dir_path, recursive = TRUE, showWarnings = FALSE)
  }
  file.path(dir_path, "cache.sqlite3")
}

.bps_cache_init <- function(con) {
  DBI::dbExecute(
    con,
    "CREATE TABLE IF NOT EXISTS responses (
       cache_key TEXT PRIMARY KEY,
       created_at REAL NOT NULL,
       payload TEXT NOT NULL
     )"
  )
}

.bps_cache_get <- function(key, cache_dir = NULL, ttl_seconds = 86400) {
  if (ttl_seconds <= 0) return(NULL)
  db_path <- .bps_cache_path(cache_dir)
  con <- DBI::dbConnect(RSQLite::SQLite(), db_path)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  .bps_cache_init(con)
  row <- DBI::dbGetQuery(
    con,
    "SELECT created_at, payload FROM responses WHERE cache_key = ?",
    params = list(key)
  )
  if (nrow(row) == 0L) return(NULL)
  if (as.numeric(Sys.time()) - row$created_at[[1]] > ttl_seconds) {
    DBI::dbExecute(con, "DELETE FROM responses WHERE cache_key = ?", params = list(key))
    return(NULL)
  }
  row$payload[[1]]
}

.bps_cache_set <- function(key, body_txt, cache_dir = NULL, ttl_seconds = 86400) {
  if (ttl_seconds <= 0) return(invisible(NULL))
  db_path <- .bps_cache_path(cache_dir)
  con <- DBI::dbConnect(RSQLite::SQLite(), db_path)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  .bps_cache_init(con)
  DBI::dbExecute(
    con,
    "INSERT OR REPLACE INTO responses (cache_key, created_at, payload) VALUES (?, ?, ?)",
    params = list(key, as.numeric(Sys.time()), body_txt)
  )
  invisible(NULL)
}

#' Clear the local bpstidy response cache
#'
#' Removes all cached BPS API responses. The cache lives in
#' `tools::R_user_dir("bpstidy", "cache")` unless `options(bpstidy.cache_dir = ...)` is set.
#'
#' @param cache_dir Optional cache directory; defaults to the package cache directory.
#' @return Invisibly returns `TRUE` if a cache file was removed, `FALSE` otherwise.
#' @export
#' @examples
#' bps_cache_clear(cache_dir = tempfile("bpstidy-cache-"))
bps_cache_clear <- function(cache_dir = NULL) {
  db_path <- file.path(.bps_cache_dir(cache_dir), "cache.sqlite3")
  invisible(file.exists(db_path) && file.remove(db_path))
}
