test_that("cache stores raw response text without rounding numbers", {
  dir <- tempfile("bpstidy-cache-")
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  body <- '{"status":"OK","datacontent":{"1":0.123456789,"2":1234567.891},"note":null}'
  bpstidy:::.bps_cache_set("k", body, cache_dir = dir)
  hit <- bpstidy:::.bps_cache_get("k", cache_dir = dir)
  expect_identical(hit, body)
  parsed <- bpstidy:::.bps_parse_body(hit, "k")
  expect_equal(parsed$datacontent[["1"]], 0.123456789)
  expect_null(parsed$note)
  expect_true(bps_cache_clear(cache_dir = dir))
})

test_that("non-JSON body gives a friendly error", {
  expect_error(bpstidy:::.bps_parse_body("<html>maintenance</html>", "u"), "bukan JSON valid")
})

test_that("URL segments are validated", {
  expect_error(bps_static("0000/../x", 1, api_key = "dummy"), "tidak valid")
  expect_error(bps_years("0000", "195/key/abc", api_key = "dummy"), "tidak valid")
})

test_that("regional domain labels follow official naming", {
  lbl <- bpstidy:::.bps_format_domain_label
  expect_identical(lbl("3500", "Jawa Timur"), "Provinsi Jawa Timur")
  expect_identical(lbl("3578", "Surabaya", "https://surabayakota.bps.go.id"), "Kota Surabaya")
  expect_identical(lbl("1101", "Simeulue", "https://simeuluekab.bps.go.id"), "Kabupaten Simeulue")
  expect_identical(lbl("0000", "Pusat"), "Indonesia")
})

static_payload <- function(table_html) {
  list(status = "OK", data = list(table_id = 9, title = "Uji", updt_date = "", table = table_html))
}

test_that("static parser skips group rows and infers decimal convention", {
  html <- paste0(
    "<table><tr><th>Wilayah</th><th>2023</th><th>2024</th></tr>",
    "<tr><td>JAWA</td><td></td><td></td></tr>",
    "<tr><td>Jawa Barat</td><td>4.15</td><td>12.345</td></tr></table>"
  )
  res <- bps_parse_static(static_payload(html), "0000", locale = "ind")
  expect_identical(res$vervar, c("Jawa Barat", "Jawa Barat"))
  expect_equal(res$value, c(4.15, 12.345))
  expect_true(any(grepl("eng", attr(res, "warnings"))))
  expect_match(attr(res, "citation")$apa7, "(t.t.)", fixed = TRUE)
})

test_that("dynamic parser warns about unmapped datacontent", {
  p <- jsonlite::fromJSON(file.path(fixture_root(), "dynamic_annual.json"), simplifyVector = FALSE)
  p$datacontent[["999999999"]] <- 1
  res <- bps_parse_dynamic(p, "0000")
  expect_true(any(grepl("tidak terpetakan", attr(res, "warnings"))))
})

test_that("CSV export starts with a UTF-8 BOM", {
  p <- jsonlite::fromJSON(file.path(fixture_root(), "dynamic_annual.json"), simplifyVector = FALSE)
  out <- tempfile(fileext = ".csv")
  on.exit(unlink(out), add = TRUE)
  bps_export_csv(bps_parse_dynamic(p, "0000", "Indonesia"), out)
  expect_identical(readBin(out, "raw", 3L), as.raw(c(0xef, 0xbb, 0xbf)))
  expect_identical(names(utils::read.csv(out, fileEncoding = "UTF-8-BOM"))[[1]], "domain_code")
})
