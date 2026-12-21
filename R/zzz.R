.onLoad <- function(libname, pkgname) {
    S7::methods_register()
    setHook(packageEvent("simona", "onLoad"), .register_simona_convert)
    if (isNamespaceLoaded("simona")) {
        .register_simona_convert()
    }
}
