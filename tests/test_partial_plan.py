import contextlib
import io
import json
from pathlib import Path
import re
import sys
import unittest
from unittest.mock import patch
import uuid


CORE = Path(__file__).resolve().parents[1] / "airootfs/usr/local/bin/horos-installer-core"
MIB = 1024 * 1024


class PartialPlanTests(unittest.TestCase):
    def plan(self, partitions, preferred=1024):
        source = CORE.read_text(encoding="utf-8")
        function = source.split("find_partial_plan() {", 1)[1]
        script = re.search(r"<<'PY'\n(.*?)\nPY\n", function, re.S).group(1)
        result = type("Result", (), {"stdout": json.dumps({"disk": {"partitions": partitions}})})()
        output = io.StringIO()
        with patch.object(sys, "argv", ["-", "/dev/nvme0n1", "16384", str(preferred)]), \
             patch("subprocess.run", return_value=result), contextlib.redirect_stdout(output):
            exec(compile(script, str(CORE), "exec"), {})
        return output.getvalue().rstrip("\n").split("\t")

    def test_no_efi_partition(self):
        fields = self.plan([{"type": "free", "start": f"{1024 * MIB}B", "end": f"{20000 * MIB - 1}B"}])
        self.assertEqual(fields, ["1024", "16384"])

    def test_existing_efi_partition(self):
        fields = self.plan([
            {"type": "primary", "number": 1, "flags": ["boot", "esp"],
             "filesystem": "fat32", "start": f"{MIB}B", "size": f"{512 * MIB}B"},
            {"type": "free", "start": f"{1024 * MIB}B", "end": f"{20000 * MIB - 1}B"},
        ])
        self.assertEqual(fields, ["1024", "16384", "/dev/nvme0n1p1", str(MIB), str(512 * MIB), "fat32"])

    def test_free_space_rounds_inward(self):
        fields = self.plan([
            {"type": "free", "start": f"{1024 * MIB + 512}B", "end": f"{20000 * MIB - 513}B"},
        ], preferred=1025)
        self.assertEqual(fields, ["1025", "16384"])
        with self.assertRaises(SystemExit) as error:
            self.plan([{ "type": "free", "start": f"{1024 * MIB + 512}B", "end": f"{20000 * MIB - 513}B" }])
        self.assertEqual(error.exception.code, 4)

    def test_requested_size_must_fit(self):
        with self.assertRaises(SystemExit) as error:
            self.plan([{"type": "free", "start": f"{1024 * MIB}B",
                        "end": f"{12000 * MIB - 1}B"}])
        self.assertEqual(error.exception.code, 3)

    def layout(self, **overrides):
        source = CORE.read_text(encoding="utf-8")
        script = source.split("def size_of(mib):", 1)[1]
        script = "def size_of(mib):" + script.split("# Kurulum sonrasi koku", 1)[0]
        state = dict(uuid=uuid, sec=512, fstype="ext4", efi=True, mode="partial",
                     esp_dev="/dev/nvme0n1p1", esp_start=MIB, esp_size=512 * MIB,
                     esp_fs="fat32", part_start=1024, part_size=16384, total_mib=50000)
        state.update(overrides)
        exec(compile(script, str(CORE), "exec"), state)
        return state["parts"], state["wipe"]

    def test_partial_layout_preserves_existing_efi(self):
        parts, wipe = self.layout()
        self.assertFalse(wipe)
        self.assertEqual(parts[0]["status"], "existing")
        self.assertEqual(parts[0]["size"]["value"], 512 * MIB)
        self.assertEqual(parts[1]["start"]["value"], 1024)

    def test_invalid_partial_layout_is_rejected(self):
        with self.assertRaises(ValueError):
            self.layout(part_size=0)


if __name__ == "__main__":
    unittest.main()
