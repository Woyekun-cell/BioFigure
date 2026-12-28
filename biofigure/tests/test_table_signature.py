import contextlib
import hashlib
import io
import math
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from table_signature import signature, source


class TableSignatureTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.base = Path(directory.name) / "tables"
        self.base.mkdir()

    def table(self, name, contents):
        file = self.base / name
        file.write_bytes(contents if isinstance(contents, bytes) else contents.encode())
        return file

    def test_values_drive_normalized_features_without_identifiers(self):
        file = self.table("private.csv", "PrivateLabel,SecretSample,value\nx,Control,-2\n"
                         "y,Control,0\nz,Case,0\nz,Case,0\nw,Case,1.25\n")
        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            result = signature(file)
        self.assertEqual(output.getvalue(), "")
        self.assertTrue(all(k.startswith("table_") and type(v) is float and
                            math.isfinite(v) and 0 <= v <= 1 for k, v in result.items()))
        self.assertEqual(result["table_duplicate_rows"], .2)
        self.assertEqual(result["table_cardinality"], (4/5 + 2/5 + 3/5) / 3)
        self.assertEqual(result["table_numeric"], 1/3)
        self.assertEqual(result["table_categorical"], 2/3)
        self.assertEqual(result["table_continuous"], 1/3)
        self.assertEqual(result["table_sparse"], 1/3)
        self.assertEqual(result["table_signed"], 1/3)
        self.assertEqual(result["table_zero"], .6)
        self.assertEqual(result["table_negative"], .2)
        self.assertEqual(result["table_positive"], .2)
        renamed = self.table("other.csv", "a,b,c\n1x,A,-3\n2y,A,0\n3z,B,0\n3z,B,0\n4w,B,4.7\n")
        self.assertEqual(signature(renamed), result)
        changed = self.table("new.csv", "a,b,c\n1x,A,1\n2y,A,1\n3z,B,2\n3z,B,2\n4w,B,1\n")
        self.assertGreater(signature(changed)["table_categorical"], result["table_categorical"])

    def test_compositions_bom_percent_and_missing(self):
        data = self.table("mix.TSV", "\ufeffid\ta\tb\n一\t60%\t40%\n二\t0.4\t0.6\n")
        result = signature(data)
        self.assertEqual(result["table_composition_rows"], 1.)
        self.assertEqual(result["table_composition_columns"], 2/3)
        self.assertEqual(result["table_proportion"], 2/3)
        self.assertEqual(result["table_unique_text"], 1/3)
        missing = signature(self.table("miss.csv", 'a,b\n20,80\nNA,\nNaN,inf\n100,null\n'))
        self.assertEqual(missing["table_missing"], 5/8)
        self.assertEqual(missing["table_composition_rows"], .25)

    def test_sample_limits_and_quoted_multiline_record(self):
        header = ",".join(f"n{i}" for i in range(33)) + "\n"
        line = '"long\nline",' + "1," * 31
        path = self.table("wide.csv", header + (line + "ignored\n") * 256)
        result = signature(path)
        self.assertEqual(result["table_rows"], 1.)
        self.assertEqual(result["table_columns"], 1.)
        other = self.table("wider.csv", (header + (line + "-200\n") * 256).encode() + b"bad,\xff\n")
        self.assertEqual(result, signature(other))

    def test_invalid_tables_and_unsupported_inputs_are_silent(self):
        self.assertEqual(signature(self.base / "missing.csv"), {})
        self.assertEqual(signature(self.table("file.xlsx", "a,b\n1,2\n")), {})
        for contents in ("", "a,b\n", "a,a\n1,2\n", "a,\n1,2\n", "a,b\n1\n",
                         "a,b\n1,2,3\n", 'a,b\n"unclosed', b"a,b\n1,\xff", b"a,b\n1,\x00"):
            with self.subTest(contents=contents):
                self.assertEqual(signature(self.table("invalid.csv", contents)), {})

    def test_source_verifies_complete_files_and_groups_all_hashes(self):
        def entry(file):
            return {"url": file.name, "sha256": hashlib.sha256(file.read_bytes()).hexdigest()}

        malformed = self.table("malformed.csv", "a,b\n1\n")
        unverified = self.table("unverified.csv", "a,b\n" + "a,b\n" * 256)
        stale = entry(unverified)
        with unverified.open("ab") as f:
            f.write(b"c,d\n")
        first = self.table("first.tsv", "x\ty\n1\t0\n")
        second = self.table("second.csv", "x,y\na,b\n")
        outside = self.table("../external.csv", "x,y\n0,1\n")
        items = [None, {}, {"url": first.name}, stale, entry(malformed),
                 dict(entry(outside), url="../external.csv"), entry(first), entry(second), entry(first)]
        row = {"resources": {"data": items}}
        expected = [entry(f)["sha256"] for f in (malformed, first, second)]
        self.assertEqual(source(row, self.base), (signature(first), expected))
        for invalid in ({}, {"resources": None}, {"resources": {"data": [stale]}}):
            self.assertEqual(source(invalid, self.base), ({}, []))


if __name__ == "__main__":
    unittest.main()
