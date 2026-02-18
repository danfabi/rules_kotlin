# Kotlin/JS Example

This example shows a minimal Kotlin/JS setup using `kt_js_library`.

Build outputs:

- `//express:hello_klib` produces a `.klib` artifact
- `//express:hello_js` produces both `.klib` and `.js` artifacts

Build command:

`bazel build --java_runtime_version=remotejdk_17 //express:hello_js`
