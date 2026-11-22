import unittest

from ci_summarize_logs import collect_diagnostics, render_error_context


class DiagnosticsParserTests(unittest.TestCase):
    def test_cmake_feature_probe_failures_are_not_build_errors(self):
        lines = [
            "-- Performing Test CHECK_CPU_ARCHITECTURE_X86 - Failed",
            "-- Performing Test HAVE_SEM_TIMEDWAIT - Failed",
            "CMake Error at CMakeLists.txt:42 (message):",
        ]
        errors, warnings = collect_diagnostics(lines)
        self.assertEqual(errors, [2])
        self.assertEqual(warnings, [])

    def test_linker_errors_and_symbol_context_are_detected(self):
        lines = [
            "Undefined symbols for architecture arm64:",
            '  "_missing_table", referenced from:',
            "    _runtime_module_count in runtime.a",
            "ld: symbol(s) not found for architecture arm64",
            "clang++: error: linker command failed with exit code 1",
        ]
        errors, warnings = collect_diagnostics(lines)
        self.assertEqual(errors, [0, 3, 4])
        self.assertEqual(warnings, [])

    def test_entire_linker_symbol_block_is_preserved(self):
        symbols = [
            "_g_fn_count_bink",
            "_g_fn_count_d3dx9",
            "_g_fn_count_exe",
            "_g_fn_table_bink",
            "_g_fn_table_d3dx9",
            "_g_fn_table_exe",
            "_gettid",
        ]
        lines = ["Undefined symbols for architecture arm64:"]
        lines.extend(f'  "{symbol}", referenced from:' for symbol in symbols)
        lines.extend(
            [
                "    _caller in runtime.a",
                "ld: symbol(s) not found for architecture arm64",
                "clang++: error: linker command failed with exit code 1",
            ]
        )
        errors, _ = collect_diagnostics(lines)
        context = "\n".join(render_error_context(lines, errors))
        for symbol in symbols:
            self.assertIn(symbol, context)

    def test_compiler_and_linker_warnings_are_separate(self):
        lines = [
            "source.m:12:4: warning: deprecated API [-Wdeprecated-declarations]",
            "ld: warning: ignoring duplicate libraries: '-lc++'",
            "##[warning]Node.js 20 is deprecated",
        ]
        errors, warnings = collect_diagnostics(lines)
        self.assertEqual(errors, [])
        self.assertEqual(warnings, [0, 1, 2])

    def test_build_failure_summary_is_detected(self):
        lines = ["The following build commands failed:", " ** BUILD FAILED **"]
        errors, warnings = collect_diagnostics(lines)
        self.assertEqual(errors, [0, 1])
        self.assertEqual(warnings, [])


if __name__ == "__main__":
    unittest.main()
