load(
    "//kotlin/internal:defs.bzl",
    _KtJsInfo = "KtJsInfo",
    _TOOLCHAIN_TYPE = "TOOLCHAIN_TYPE",
)
load(":impl.bzl", "kt_js_import_impl", "kt_js_library_impl", "kt_js_test_impl")

"""kt_js_import exposes .klib files to other kt_js_library targets."""
kt_js_import = rule(
    implementation = kt_js_import_impl,
    attrs = {
        "klibs": attr.label_list(
            doc = "One or more klib targets that model a kotlin/js library",
            allow_files = [".klib"],
        ),
    },
    toolchains = [_TOOLCHAIN_TYPE],
    provides = [_KtJsInfo],
)

"""kt_js_library compiles Kotlin to klib and optionally emits JS output at a leaf."""
kt_js_library = rule(
    implementation = kt_js_library_impl,
    attrs = {
        "srcs": attr.label_list(
            doc = "A list of source files to be transpiled to JS",
            allow_files = [".kt"],
        ),
        "deps": attr.label_list(
            doc = "A list of other kt_js_library targets this library depends on",
            providers = [_KtJsInfo],
        ),
        "output_kind": attr.string(
            values = ["klib", "js"],
            default = "klib",
            doc = "The output to generate, either only klib or klib plus js",
        ),
        "compilation_mode": attr.string(
            values = ["auto", "development", "production"],
            default = "auto",
            doc = "Compilation profile for JS IR optimization. In auto mode, opt uses production and other modes use development.",
        ),
        "sourcemap": attr.bool(
            default = False,
            doc = "Whether to emit sourcemaps (supported only when output_kind is js)",
        ),
        "_js_stdlib": attr.label(
            default = Label("//kotlin/compiler:kotlin-stdlib-js-klib"),
            providers = [_KtJsInfo],
        ),
        "es_target": attr.string(
            values = ["es5", "es2015"],
            default = "es5",
        ),
        "module_kind": attr.string(
            values = ["plain", "umd", "amd", "commonjs", "es"],
            default = "commonjs",
        ),
    },
    toolchains = [_TOOLCHAIN_TYPE],
    provides = [_KtJsInfo],
)

"""kt_js_test compiles Kotlin to JS and executes it with Node.js."""
kt_js_test = rule(
    implementation = kt_js_test_impl,
    attrs = {
        "srcs": attr.label_list(
            doc = "A list of source files to be transpiled to JS for this test",
            allow_files = [".kt"],
        ),
        "deps": attr.label_list(
            doc = "A list of other kt_js_library/kt_js_import targets this test depends on",
            providers = [_KtJsInfo],
        ),
        "data": attr.label_list(
            doc = "Runtime data files for the test",
            allow_files = True,
        ),
        "node": attr.label(
            doc = "Node.js executable target used to run the test hermetically. If unset, falls back to NODE_BINARY or node on PATH.",
            executable = True,
            cfg = "exec",
            allow_files = True,
        ),
        "compilation_mode": attr.string(
            values = ["auto", "development", "production"],
            default = "auto",
            doc = "Compilation profile for JS IR optimization. In auto mode, opt uses production and other modes use development.",
        ),
        "sourcemap": attr.bool(
            default = False,
            doc = "Whether to emit sourcemaps for the generated JS output",
        ),
        "_js_stdlib": attr.label(
            default = Label("//kotlin/compiler:kotlin-stdlib-js-klib"),
            providers = [_KtJsInfo],
        ),
        "_js_test_runtime": attr.label(
            default = Label("//kotlin/compiler:kotlin-test-js-klib"),
            providers = [_KtJsInfo],
        ),
        "es_target": attr.string(
            values = ["es5", "es2015"],
            default = "es5",
        ),
        "module_kind": attr.string(
            values = ["plain", "umd", "amd", "commonjs", "es"],
            default = "commonjs",
        ),
        "_windows_constraint": attr.label(default = "@platforms//os:windows"),
    },
    toolchains = [_TOOLCHAIN_TYPE],
    test = True,
)
