fixture_root <- function() {
  pkg_ext <- system.file("extdata", "fixtures", package = "bpstidy")
  candidates <- c(
    file.path("..", "..", "..", "spec", "fixtures"),
    file.path("..", "..", "spec", "fixtures"),
    file.path("spec", "fixtures"),
    pkg_ext
  )
  for (cand in candidates) {
    if (nzchar(cand) && dir.exists(cand)) return(normalizePath(cand))
  }
  stop("Direktori fixtures tidak ditemukan.")
}
