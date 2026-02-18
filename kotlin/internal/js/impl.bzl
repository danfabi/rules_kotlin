load(
    "//kotlin/internal:defs.bzl",
    _KtJsInfo = "KtJsInfo",
    _TOOLCHAIN_TYPE = "TOOLCHAIN_TYPE",
)
load("//kotlin/internal/utils:utils.bzl", "utils")

def js_resolve_compilation_mode(compilation_mode, compilation_mode_var):
    if compilation_mode == "auto":
        return "production" if compilation_mode_var == "opt" else "development"
    return compilation_mode

def js_mode_passthrough_flags(js_mode):
    if js_mode == "production":
        return [
            "-Xir-dce=true",
            "-Xir-minimized-member-names=true",
        ]
    return [
        "-Xir-dce=false",
        "-Xir-minimized-member-names=false",
    ]

def kt_js_import_impl(ctx):
    klibs = depset(ctx.files.klibs)
    return [
        DefaultInfo(files = klibs),
        _KtJsInfo(
            js_file = depset(),
            klibs = klibs,
            transitive_klibs = klibs,
        ),
    ]

def kt_js_library_impl(ctx):
    if ctx.attr.output_kind == "klib" and ctx.attr.sourcemap:
        fail("sourcemap can only be generated with js output_kind")

    module_name = utils.derive_module_name(ctx)
    builder_args = utils.init_args(ctx, "kt_js_library", module_name)

    klib = ctx.actions.declare_file("{}.klib".format(ctx.label.name))
    outputs = [klib]
    builder_args.add("--kotlin_output_js_klib", klib.path)

    js_file = None
    output_group_js = None
    if ctx.attr.output_kind == "js":
        js_file = ctx.actions.declare_file("{}.js".format(ctx.label.name))
        builder_args.add("--kotlin_output_js", js_file.path)
        outputs.append(js_file)
        output_group_js = depset([js_file])

    toolchains = ctx.toolchains[_TOOLCHAIN_TYPE]
    dep_klibs = [dep[_KtJsInfo].klibs for dep in ctx.attr.deps]
    transitive_klibs = depset(
        transitive = [ctx.attr._js_stdlib[_KtJsInfo].transitive_klibs] + [
            dep[_KtJsInfo].transitive_klibs
            for dep in ctx.attr.deps
        ],
    )
    libraries = depset(transitive = [ctx.attr._js_stdlib[_KtJsInfo].klibs] + dep_klibs)

    builder_args.add_all("--sources", ctx.files.srcs)
    js_mode = js_resolve_compilation_mode(ctx.attr.compilation_mode, ctx.var.get("COMPILATION_MODE", ""))
    js_mode_flags = js_mode_passthrough_flags(js_mode)

    builder_args.add_all(
        "--kotlin_js_passthrough_flags",
        js_mode_flags + [
            "-target={}".format(ctx.attr.es_target),
            "-module-kind={}".format(ctx.attr.module_kind),
        ],
    )
    builder_args.add("--strict_kotlin_deps", "off")
    builder_args.add("--reduced_classpath_mode", "off")
    builder_args.add_all("--kotlin_js_libraries", libraries, omit_if_empty = False)

    builder_inputs, _, input_manifests = ctx.resolve_command(
        tools = [toolchains.kotlinbuilder, toolchains.kotlin_home],
    )
    ctx.actions.run(
        mnemonic = "KotlinJsCompile",
        inputs = depset(builder_inputs + ctx.files.srcs, transitive = [libraries]),
        outputs = outputs,
        executable = toolchains.kotlinbuilder.files_to_run.executable,
        tools = [
            toolchains.kotlinbuilder.files_to_run,
            toolchains.kotlin_home.files_to_run,
        ],
        execution_requirements = {"supports-workers": "1"},
        arguments = [ctx.actions.args().add_all(toolchains.builder_args), builder_args],
        progress_message = "Compiling Kotlin to JS %%{label} { kt: %d }" % len(ctx.files.srcs),
        input_manifests = input_manifests,
    )

    js_info_fields = {
        "js_file": depset([js_file]) if js_file != None else depset(),
        "klibs": depset([klib]),
        "transitive_klibs": depset(direct = [klib], transitive = [transitive_klibs]),
    }

    if output_group_js == None:
        output_group = OutputGroupInfo(klib = depset([klib]))
    else:
        output_group = OutputGroupInfo(js = output_group_js, klib = depset([klib]))

    return [
        DefaultInfo(files = depset(outputs)),
        _KtJsInfo(**js_info_fields),
        output_group,
    ]
