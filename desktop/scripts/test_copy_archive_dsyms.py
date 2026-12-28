"""Mac-only regression tests using universal Mach-O framework fixtures."""
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

SCRIPT = Path(__file__).with_name('copy_archive_dsyms.sh')


def uuids(path):
    return set(re.findall(r'UUID: ([A-F0-9-]+)', subprocess.check_output(
        ['xcrun', 'dwarfdump', '--uuid', str(path)], text=True)))


class ArchiveSymbolsTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='mac archive symbols ')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.app = self.root / 'Evolve.app'
        self.binary = self.app / 'Contents/Frameworks/Sentry.framework/Versions/A/Sentry'
        self.binary.parent.mkdir(parents=True)
        self.dest = self.root / 'dSYMs/Sentry.framework.dSYM'
        self.dest.parent.mkdir()
        self.env = dict(os.environ, ACTION='install',
                        CODESIGNING_FOLDER_PATH=str(self.app),
                        DWARF_DSYM_FOLDER_PATH=str(self.dest.parent),
                        BUILD_DIR=str(self.root / 'Build/Products'),
                        BUILT_PRODUCTS_DIR=str(self.root / 'products'))

    def compile(self, code=''):
        subprocess.run(['xcrun', 'clang', '-dynamiclib', '-arch', 'x86_64',
                        '-arch', 'arm64', '-x', 'c', '-', '-o', str(self.binary)],
                       input=code, text=True, check=True)

    def symbols(self, destination, arch=None):
        destination.parent.mkdir(parents=True, exist_ok=True)
        cmd = ['xcrun', 'dsymutil', '--quiet']
        if arch:
            cmd.append('--arch=' + arch)
        subprocess.run([*cmd, str(self.binary), '-o', str(destination)], check=True)

    def run_script(self):
        return subprocess.run(['sh', str(SCRIPT)], env=self.env,
                              capture_output=True, text=True)

    def test_repairs_partial_universal_stub_symbols(self):
        self.compile()
        self.symbols(self.dest, 'x86_64')
        self.assertEqual(len(uuids(self.dest)), 1)
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(uuids(self.binary), uuids(self.dest))

    def test_existing_complete_symbols_survive_unrelated_package_variant(self):
        self.compile()
        self.symbols(self.dest)
        dwarf = self.dest / 'Contents/Resources/DWARF/Sentry'
        original = dwarf.stat().st_mtime_ns
        self.symbols(self.root / 'SourcePackages/artifacts/other/Sentry.framework.dSYM', 'x86_64')
        self.assertEqual(self.run_script().returncode, 0)
        self.assertEqual(dwarf.stat().st_mtime_ns, original)
        self.assertEqual(uuids(self.binary), uuids(self.dest))

    def test_real_sdk_uses_complete_candidate_instead_of_partial_candidate(self):
        self.compile('int sdk_function(void) { return 42; }')
        self.symbols(self.root / 'SourcePackages/artifacts/partial/Sentry.framework.dSYM', 'x86_64')
        self.symbols(self.root / 'SourcePackages/artifacts/full/Sentry.framework.dSYM')
        result = self.run_script()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(uuids(self.binary), uuids(self.dest))
        self.assertIn('forwarded dSYM', result.stdout)

    def test_real_sdk_without_matching_symbols_fails(self):
        self.compile('int sdk_function(void) { return 42; }')
        result = self.run_script()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('supply its matching SDK dSYM', result.stdout)
        self.assertFalse(self.dest.exists())

    def test_regular_build_does_not_generate_symbols(self):
        self.compile()
        self.env['ACTION'] = 'build'
        self.assertEqual(self.run_script().returncode, 0)
        self.assertFalse(self.dest.exists())


if __name__ == '__main__':
    unittest.main()
