test_that("bps_clean_value matches Python cleaner rules", {
  cases <- list(
    list(4.3, "ind", 4.3, ""),
    list(100L, "ind", 100.0, ""),
    list("4,15", "ind", 4.15, ""),
    list("625.400,50*", "ind", 625400.5, "sementara"),
    list("630.100,00**", "ind", 630100.0, "sangat_sementara"),
    list("1.250.000***", "ind", 1250000.0, "sangat_sangat_sementara"),
    list("5,2*)", "ind", 5.2, "sementara"),
    list("1.234,5 **)", "ind", 1234.5, "sangat_sementara"),
    list("nan", "ind", NA_real_, "non_numerik:nan"),
    list("inf", "ind", NA_real_, "non_numerik:inf"),
    list("1_000", "ind", NA_real_, "non_numerik:1_000"),
    list("512.000", "ind", 512000.0, ""),
    list("0.125", "ind", 0.125, ""),
    list("1,234.50", "eng", 1234.5, ""),
    list("12.5r", "ind", 12.5, "diperbaiki"),
    list("45,2 e", "ind", 45.2, "estimasi"),
    list("-", "ind", NA_real_, "tidak_tersedia"),
    list("n/a", "ind", NA_real_, "tidak_tersedia"),
    list("", "ind", NA_real_, "tidak_tersedia"),
    list(NULL, "ind", NA_real_, "tidak_tersedia")
  )

  for (cs in cases) {
    res <- bps_clean_value(cs[[1]], locale = cs[[2]])
    if (is.na(cs[[3]])) {
      expect_true(is.na(res$value))
    } else {
      expect_equal(res$value, cs[[3]])
    }
    expect_identical(res$flag, cs[[4]])
  }
})
