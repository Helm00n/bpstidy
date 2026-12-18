read_expected <- function(rel_path) {
  p <- file.path(fixture_root(), rel_path)
  df <- utils::read.csv(p, stringsAsFactors = FALSE, colClasses = "character", check.names = FALSE)
  df
}

compare_with_golden <- function(tbl, expected_rel) {
  exp_df <- read_expected(expected_rel)
  expect_equal(nrow(tbl), nrow(exp_df))
  expect_identical(names(tbl), names(exp_df))

  for (col in names(exp_df)) {
    if (col == "value") {
      exp_num <- suppressWarnings(as.numeric(exp_df[[col]]))
      expect_equal(tbl[[col]], exp_num, tolerance = 1e-9)
    } else {
      expect_identical(as.character(tbl[[col]]), as.character(exp_df[[col]]))
    }
  }
}

test_that("R parsers match Python illustrative golden fixtures 100%", {
  root <- fixture_root()

  p1 <- jsonlite::fromJSON(file.path(root, "dynamic_annual.json"), simplifyVector = FALSE)
  r1 <- bps_parse_dynamic(p1, "0000", "Indonesia", accessed_on = as.Date("2026-12-18"))
  compare_with_golden(r1, "dynamic_annual_expected.csv")

  p2 <- jsonlite::fromJSON(file.path(root, "dynamic_monthly_flags.json"), simplifyVector = FALSE)
  r2 <- bps_parse_dynamic(p2, "3500", "Jawa Timur", accessed_on = as.Date("2026-12-18"))
  compare_with_golden(r2, "dynamic_monthly_flags_expected.csv")

  p3 <- jsonlite::fromJSON(file.path(root, "static_html_table.json"), simplifyVector = FALSE)
  r3 <- bps_parse_static(p3, "0000", "Indonesia", accessed_on = as.Date("2026-12-18"))
  compare_with_golden(r3, "static_html_table_expected.csv")
})

test_that("R parsers match Python LIVE recorded BPS fixtures 100%", {
  rec <- file.path(fixture_root(), "recorded")
  skip_if_not(file.exists(file.path(rec, "dynamic_0000_195.json")))

  for (nm in c("dynamic_0000_195", "dynamic_0000_503")) {
    p <- jsonlite::fromJSON(file.path(rec, paste0(nm, ".json")), simplifyVector = FALSE)
    res <- bps_parse_dynamic(p, "0000", "Indonesia", accessed_on = as.Date("2026-12-18"))
    compare_with_golden(res, file.path("recorded", paste0(nm, "_expected.csv")))
  }

  sp <- jsonlite::fromJSON(file.path(rec, "static_0000_2264.json"), simplifyVector = FALSE)
  sres <- bps_parse_static(sp, "0000", "Indonesia", accessed_on = as.Date("2026-12-18"))
  expect_equal(nrow(sres), 60L)
  expect_match(attr(sres, "citation")$methodology_note, "Opening stock = stock 2019")
  compare_with_golden(sres, file.path("recorded", "static_0000_2264_expected.csv"))
})
