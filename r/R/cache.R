# SQLite TTL disk cache untuk bpstidy R (tanpa menyimpan API key)

.bps_cache_path <- function(cache_dir = NULL) {
  dir_path <- if (is.null(cache_dir)) {
    file.path(tools::R_user_dir("bpstidy", which = "cache"))
  } else {
    cache_dir
  }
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
  jsonlite::fromJSON(row$payload[[1]], simplifyVector = FALSE)
}

.bps_cache_set <- function(key, payload, cache_dir = NULL, ttl_seconds = 86400) {
  if (ttl_seconds <= 0) return(invisible(NULL))
  db_path <- .bps_cache_path(cache_dir)
  con <- DBI::dbConnect(RSQLite::SQLite(), db_path)
  on.exit(DBI::dbDisconnect(con), add = TRUE)
  .bps_cache_init(con)
  DBI::dbExecute(
    con,
    "INSERT OR REPLACE INTO responses (cache_key, created_at, payload) VALUES (?, ?, ?)",
    params = list(key, as.numeric(Sys.time()), jsonlite::toJSON(payload, auto_unbox = TRUE))
  )
  invisible(NULL)
}
