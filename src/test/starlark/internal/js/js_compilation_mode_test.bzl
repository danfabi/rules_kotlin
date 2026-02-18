load(
    "@bazel_skylib//lib:unittest.bzl",
    "asserts",
    "unittest",
)
load(
    "//kotlin/internal/js:impl.bzl",
    "js_mode_passthrough_flags",
    "js_resolve_compilation_mode",
)

def _resolve_mode_test(ctx):
    env = unittest.begin(ctx)

    asserts.equals(
        env,
        "development",
        js_resolve_compilation_mode("auto", "fastbuild"),
    )
    asserts.equals(
        env,
        "production",
        js_resolve_compilation_mode("auto", "opt"),
    )
    asserts.equals(
        env,
        "development",
        js_resolve_compilation_mode("development", "opt"),
    )
    asserts.equals(
        env,
        "production",
        js_resolve_compilation_mode("production", "fastbuild"),
    )

    return unittest.end(env)

resolve_mode_test = unittest.make(_resolve_mode_test)

def _passthrough_flags_test(ctx):
    env = unittest.begin(ctx)

    asserts.equals(
        env,
        [
            "-Xir-dce=true",
            "-Xir-minimized-member-names=true",
        ],
        js_mode_passthrough_flags("production"),
    )
    asserts.equals(
        env,
        [
            "-Xir-dce=false",
            "-Xir-minimized-member-names=false",
        ],
        js_mode_passthrough_flags("development"),
    )

    return unittest.end(env)

passthrough_flags_test = unittest.make(_passthrough_flags_test)

def js_compilation_mode_test_suite(name):
    unittest.suite(
        name,
        resolve_mode_test,
        passthrough_flags_test,
    )
