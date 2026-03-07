load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")
load("@bazel_skylib//rules:write_file.bzl", "write_file")
load("//kotlin:js.bzl", "kt_js_test")

def _kt_js_test_launcher_test_impl(ctx):
    env = analysistest.begin(ctx)

    launcher_actions = [
        action
        for action in analysistest.target_actions(env)
        if action.mnemonic == "FileWrite" and (
            action.outputs.to_list()[0].path.endswith(".sh") or
            action.outputs.to_list()[0].path.endswith(".cmd")
        )
    ]

    asserts.equals(
        env,
        1,
        len(launcher_actions),
        "expected one generated launcher for kt_js_test",
    )

    launcher_content = launcher_actions[0].content
    asserts.true(
        env,
        "NODE_RLOCATION" in launcher_content,
        "launcher should resolve hermetic node runfile when configured",
    )
    asserts.true(
        env,
        "NODE_BINARY" in launcher_content,
        "launcher should keep NODE_BINARY fallback",
    )
    asserts.true(
        env,
        "Node.js not found" in launcher_content,
        "launcher should emit a useful error when node is unavailable",
    )

    return analysistest.end(env)

kt_js_test_launcher_test = analysistest.make(_kt_js_test_launcher_test_impl)

def js_test_rule_test_suite(name):
    write_file(
        name = "kt_js_test_subject_src",
        out = "KtJsTestSubject.kt",
        content = [
            "import kotlin.test.assertEquals",
            "",
            "fun main() {",
            "  assertEquals(2, 1 + 1)",
            "}",
        ],
        tags = ["manual"],
    )

    write_file(
        name = "fake_node",
        out = "fake_node.sh",
        content = [
            "#!/usr/bin/env bash",
            "echo fake node",
        ],
        is_executable = True,
        tags = ["manual"],
    )

    kt_js_test(
        name = "kt_js_test_subject",
        srcs = [":kt_js_test_subject_src"],
        node = ":fake_node",
        tags = ["manual"],
    )

    kt_js_test_launcher_test(
        name = "kt_js_test_launcher_test",
        target_under_test = ":kt_js_test_subject",
        tags = ["manual"],
    )

    native.test_suite(
        name = name,
        tests = [":kt_js_test_launcher_test"],
    )
