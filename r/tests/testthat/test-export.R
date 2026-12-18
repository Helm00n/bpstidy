test_that("bps_export_csv and bps_export_xlsx produce clean 2-sheet Excel", {
  root <- fixture_root()
  p <- jsonlite::fromJSON(file.path(root, "dynamic_annual.json"), simplifyVector = FALSE)
  tbl <- bps_parse_dynamic(p, "0000", "Indonesia", accessed_on = as.Date("2026-12-18"))

  tmp_csv <- tempfile(fileext = ".csv")
  tmp_xlsx <- tempfile(fileext = ".xlsx")
  on.exit(unlink(c(tmp_csv, tmp_xlsx)), add = TRUE)

  bps_export_csv(tbl, tmp_csv)
  expect_true(file.exists(tmp_csv))

  bps_export_xlsx(tbl, tmp_xlsx)
  expect_true(file.exists(tmp_xlsx))
  expect_identical(openxlsx::getSheetNames(tmp_xlsx), c("Data", "Metadata_Sitasi"))

  data_sheet <- openxlsx::read.xlsx(tmp_xlsx, sheet = "Data")
  expect_equal(nrow(data_sheet), 4L)
  expect_true(is.numeric(data_sheet$value))

  meta_sheet <- openxlsx::read.xlsx(tmp_xlsx, sheet = "Metadata_Sitasi")
  expect_true("Sitasi APA 7" %in% meta_sheet$Field)
  expect_true(any(grepl("Badan Pusat Statistik", meta_sheet$Value)))
})
