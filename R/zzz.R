# Assisted-by: Claude (Anthropic). See "AI use" in README.md.

.onLoad <- function(libname, pkgname) {
    S7::S7_on_load()
    setHook(packageEvent("simona", "onLoad"), .register_simona_convert)
    if (isNamespaceLoaded("simona")) {
        .register_simona_convert()
    }
}

.onUnload <- function(libpath) {
    S7::S7_on_unload()
}

# After every top-level method<- (zzz.R collates last).
S7::S7_on_build()
