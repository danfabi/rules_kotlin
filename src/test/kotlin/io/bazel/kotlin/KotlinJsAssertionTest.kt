package io.bazel.kotlin

import kotlin.test.assertContains
import org.junit.Test

class KotlinJsAssertionTest : KotlinAssertionTestCase("src/test/data/js") {

  @Test
  fun testBasicTargetHasKlibManifest() {
    jarTestCase(
      name = "singleunit/singleunit.klib",
      description = "Single kt_js_library target produces valid klib",
    ) {
      assertContainsEntries("default/manifest")

      val entry = getEntry("default/manifest")
      getInputStream(entry).bufferedReader().use {
        val manifestContent = it.readText()
        assertContains(manifestContent, "builtins_platform=JS")
        assertContains(manifestContent, "unique_name=src_test_data_js_singleunit")
      }
    }
  }

  @Test
  fun testTargetWithDepsHasKlibManifest() {
    jarTestCase(
      name = "deps/main.klib",
      description = "kt_js_library with deps produces valid klib",
    ) {
      assertContainsEntries("default/manifest")

      val entry = getEntry("default/manifest")
      getInputStream(entry).bufferedReader().use {
        val manifestContent = it.readText()
        assertContains(manifestContent, "builtins_platform=JS")
        assertContains(manifestContent, "unique_name=src_test_data_js_deps-main")
      }
    }
  }
}
