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

def _compile_to_js(ctx, rule_kind, module_name, libraries, outputs):
    builder_args = utils.init_args(ctx, rule_kind, module_name)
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

    if outputs["klib"] != None:
        builder_args.add("--kotlin_output_js_klib", outputs["klib"].path)
    if outputs["js"] != None:
        builder_args.add("--kotlin_output_js", outputs["js"].path)
    if outputs["sourcemap"] != None:
        builder_args.add("--kotlint_output_js_sourcemap", outputs["sourcemap"].path)

    action_outputs = [outputs["klib"]]
    if outputs["js"] != None:
        action_outputs.append(outputs["js"])
    if outputs["sourcemap"] != None:
        action_outputs.append(outputs["sourcemap"])

    toolchains = ctx.toolchains[_TOOLCHAIN_TYPE]
    builder_inputs, _, input_manifests = ctx.resolve_command(
        tools = [toolchains.kotlinbuilder, toolchains.kotlin_home],
    )
    ctx.actions.run(
        mnemonic = "KotlinJsCompile",
        inputs = depset(builder_inputs + ctx.files.srcs, transitive = [libraries]),
        outputs = action_outputs,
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

def _declare_js_outputs(ctx, *, require_js):
    klib = ctx.actions.declare_file("{}.klib".format(ctx.label.name))
    js_file = ctx.actions.declare_file("{}.js".format(ctx.label.name)) if require_js else None
    sourcemap = ctx.actions.declare_file("{}.js.map".format(ctx.label.name)) if require_js and ctx.attr.sourcemap else None
    return {
        "klib": klib,
        "js": js_file,
        "sourcemap": sourcemap,
    }

def _collect_js_libraries(ctx, extra_klib_roots = []):
    dep_klibs = [dep[_KtJsInfo].klibs for dep in ctx.attr.deps]
    transitive_klibs = depset(
        transitive = [
            ctx.attr._js_stdlib[_KtJsInfo].transitive_klibs,
        ] + [dep[_KtJsInfo].transitive_klibs for dep in ctx.attr.deps] + [
            root[_KtJsInfo].transitive_klibs
            for root in extra_klib_roots
        ],
    )
    libraries = depset(
        transitive = [ctx.attr._js_stdlib[_KtJsInfo].klibs] + dep_klibs + [
            root[_KtJsInfo].klibs
            for root in extra_klib_roots
        ],
    )
    return libraries, transitive_klibs

def kt_js_library_impl(ctx):
    if ctx.attr.output_kind == "klib" and ctx.attr.sourcemap:
        fail("sourcemap can only be generated with js output_kind")

    module_name = utils.derive_module_name(ctx)
    outputs = _declare_js_outputs(ctx, require_js = ctx.attr.output_kind == "js")
    libraries, transitive_klibs = _collect_js_libraries(ctx)
    _compile_to_js(ctx, "kt_js_library", module_name, libraries, outputs)

    produced = [outputs["klib"]]
    if outputs["js"] != None:
        produced.append(outputs["js"])
    if outputs["sourcemap"] != None:
        produced.append(outputs["sourcemap"])

    js_info_fields = {
        "js_file": depset([outputs["js"]]) if outputs["js"] != None else depset(),
        "klibs": depset([outputs["klib"]]),
        "transitive_klibs": depset(direct = [outputs["klib"]], transitive = [transitive_klibs]),
    }

    if outputs["js"] == None:
        output_group = OutputGroupInfo(klib = depset([outputs["klib"]]))
    else:
        output_group = OutputGroupInfo(js = depset([outputs["js"]]), klib = depset([outputs["klib"]]))

    return [
        DefaultInfo(files = depset(produced)),
        _KtJsInfo(**js_info_fields),
        output_group,
    ]

def _is_windows(ctx):
    windows_constraint = ctx.attr._windows_constraint[platform_common.ConstraintValueInfo]
    return ctx.target_platform_has_constraint(windows_constraint)

def _write_test_launcher(ctx, js_file):
    hermetic_node = ctx.executable.node if hasattr(ctx.executable, "node") else None

    node_rlocation = None
    if hermetic_node != None:
        if hermetic_node.short_path.startswith("../"):
            node_rlocation = hermetic_node.short_path[3:]
        else:
            node_rlocation = "{}/{}".format(ctx.workspace_name, hermetic_node.short_path)

    if _is_windows(ctx):
        launcher = ctx.actions.declare_file("{}.cmd".format(ctx.label.name))
        launcher_content = """@echo off
setlocal enabledelayedexpansion

set "NODE_BIN="
set "NODE_RLOCATION={node_rlocation}"
if not "%NODE_RLOCATION%"=="" (
  if not "%RUNFILES_MANIFEST_FILE%"=="" (
    for /f "tokens=1,* delims= " %%a in ('findstr /b /c:"%NODE_RLOCATION% " "%RUNFILES_MANIFEST_FILE%"') do (
      set "NODE_BIN=%%b"
      goto :node_found
    )
  )
  if not "%TEST_SRCDIR%"=="" (
    set "NODE_BIN=%TEST_SRCDIR%\\%NODE_RLOCATION:/=\\%"
  )
)

if "%NODE_BIN%"=="" if "%NODE_BINARY%"=="" (
  set "NODE_BIN=node"
) else if "%NODE_BIN%"=="" (
  set "NODE_BIN=%NODE_BINARY%"
)

:node_found
where "%NODE_BIN%" >NUL 2>NUL
if errorlevel 1 (
  echo ERROR: Node.js not found. Set NODE_BINARY or install node on PATH. 1>&2
  exit /b 1
)
set "JS_ENTRY=%TEST_SRCDIR%\\%TEST_WORKSPACE%\\{entry}"
call "%NODE_BIN%" "%JS_ENTRY%"
exit /b %ERRORLEVEL%
""".format(
            entry = js_file.short_path.replace("/", "\\"),
            node_rlocation = node_rlocation if node_rlocation != None else "",
        )
    else:
        launcher = ctx.actions.declare_file("{}.sh".format(ctx.label.name))
        launcher_content = """#!/usr/bin/env bash
set -euo pipefail
NODE_BIN=""
NODE_RLOCATION="{node_rlocation}"
if [[ -n "${{NODE_RLOCATION}}" ]]; then
  if [[ -n "${{RUNFILES_MANIFEST_FILE:-}}" ]]; then
    NODE_BIN="$(grep -m1 "^${{NODE_RLOCATION}} " "${{RUNFILES_MANIFEST_FILE}}" | sed 's/^[^ ]* //' || true)"
  elif [[ -n "${{TEST_SRCDIR:-}}" ]]; then
    NODE_BIN="${{TEST_SRCDIR}}/${{NODE_RLOCATION}}"
  fi
fi
if [[ -z "${{NODE_BIN}}" ]]; then
  NODE_BIN="${{NODE_BINARY:-node}}"
fi
if ! command -v "${{NODE_BIN}}" >/dev/null 2>&1; then
  echo "ERROR: Node.js not found. Set NODE_BINARY or install node on PATH." >&2
  exit 1
fi
JS_ENTRY="${{TEST_SRCDIR}}/${{TEST_WORKSPACE}}/{entry}"
exec "${{NODE_BIN}}" "${{JS_ENTRY}}"
""".format(
            entry = js_file.short_path,
            node_rlocation = node_rlocation if node_rlocation != None else "",
        )

    ctx.actions.write(
        output = launcher,
        content = launcher_content,
        is_executable = True,
    )
    return launcher

def kt_js_test_impl(ctx):
    module_name = utils.derive_module_name(ctx)
    outputs = _declare_js_outputs(ctx, require_js = True)
    libraries, _ = _collect_js_libraries(ctx, extra_klib_roots = [ctx.attr._js_test_runtime])
    _compile_to_js(ctx, "kt_js_test", module_name, libraries, outputs)

    launcher = _write_test_launcher(ctx, outputs["js"])
    files = [launcher, outputs["klib"], outputs["js"]]
    if outputs["sourcemap"] != None:
        files.append(outputs["sourcemap"])
    if hasattr(ctx.executable, "node") and ctx.executable.node != None:
        files.append(ctx.executable.node)

    return [
        DefaultInfo(
            files = depset(files),
            executable = launcher,
            runfiles = ctx.runfiles(
                files = [outputs["js"]] + ([outputs["sourcemap"]] if outputs["sourcemap"] != None else []) + ctx.files.data,
                transitive_files = depset([ctx.executable.node]) if hasattr(ctx.executable, "node") and ctx.executable.node != None else depset(),
            ).merge_all([
                dep[DefaultInfo].default_runfiles
                for dep in ctx.attr.data + ([ctx.attr.node] if hasattr(ctx.attr, "node") and ctx.attr.node != None else [])
                if DefaultInfo in dep
            ]),
        ),
        OutputGroupInfo(js = depset([outputs["js"]]), klib = depset([outputs["klib"]])),
    ]
