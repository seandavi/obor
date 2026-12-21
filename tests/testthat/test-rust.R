test_that("the Rust library is loaded", {
    expect_type(obor:::rust_info(), "character")
})
