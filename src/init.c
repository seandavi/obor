
// clang-format sorts includes unless SortIncludes: Never. However, the ordering
// does matter here. So, we need to disable clang-format for safety.

// clang-format off
#include <stdint.h>
#include <Rinternals.h>
#include <R_ext/Parse.h>
// clang-format on

#include "rust/api.h"

static uintptr_t TAGGED_POINTER_MASK = (uintptr_t)1;

SEXP handle_result(SEXP res_) {
    uintptr_t res = (uintptr_t)res_;

    // An error is indicated by tag.
    if ((res & TAGGED_POINTER_MASK) == 1) {
        // Remove tag
        SEXP res_aligned = (SEXP)(res & ~TAGGED_POINTER_MASK);

        // Currently, there are two types of error cases:
        //
        //   1. Error from Rust code
        //   2. Error from R's C API, which is caught by R_UnwindProtect()
        //
        if (TYPEOF(res_aligned) == CHARSXP) {
            // In case 1, the result is an error message that can be passed to
            // Rf_errorcall() directly.
            Rf_errorcall(R_NilValue, "%s", CHAR(res_aligned));
        } else {
            // In case 2, the result is the token to restart the
            // cleanup process on R's side.
            R_ContinueUnwind(res_aligned);
        }
    }

    return (SEXP)res;
}

SEXP savvy_parse_obo__impl(SEXP c_arg__path, SEXP c_arg__tables, SEXP c_arg__include_obsolete, SEXP c_arg__strict, SEXP c_arg__threads) {
    SEXP res = savvy_parse_obo__ffi(c_arg__path, c_arg__tables, c_arg__include_obsolete, c_arg__strict, c_arg__threads);
    return handle_result(res);
}

SEXP savvy_parse_obograph__impl(SEXP c_arg__path, SEXP c_arg__tables, SEXP c_arg__include_obsolete) {
    SEXP res = savvy_parse_obograph__ffi(c_arg__path, c_arg__tables, c_arg__include_obsolete);
    return handle_result(res);
}

SEXP savvy_rust_info__impl(void) {
    SEXP res = savvy_rust_info__ffi();
    return handle_result(res);
}


static const R_CallMethodDef CallEntries[] = {
    {"savvy_parse_obo__impl", (DL_FUNC) &savvy_parse_obo__impl, 5},
    {"savvy_parse_obograph__impl", (DL_FUNC) &savvy_parse_obograph__impl, 3},
    {"savvy_rust_info__impl", (DL_FUNC) &savvy_rust_info__impl, 0},
    {NULL, NULL, 0}
};

void R_init_obor(DllInfo *dll) {
    R_registerRoutines(dll, NULL, CallEntries, NULL, NULL);
    R_useDynamicSymbols(dll, FALSE);

    // Functions for initialization, if any.

}
