test_that("validate_obo reports malformed frames", {
    ok <- validate_obo(system.file("extdata", "mini.obo", package = "obor"))
    expect_identical(nrow(ok), 0L)
    expect_named(ok, c("line", "column", "message"))

    bad <- validate_obo(test_path("fixtures", "bad.obo"))
    expect_identical(bad$line, 24L)
    expect_identical(bad$column, 39L) # the backslash
    expect_match(bad$message, "expected")
    expect_error(validate_obo("nope.obo"), "file not found")
})
