import unittest
from pathlib import Path
import runpy

req = runpy.run_path("scripts/limon-wheel-requirements.py")["requirements"]

class LimonRequirementsTests(unittest.TestCase):
    def test_includes_build_base_and_providers(self):
        data = {"build-system": {"requires": ["hatchling"]},
                "project": {"dependencies": ["requests"],
                            "optional-dependencies": {"openai": ["sdk"], "all": ["sdk"]}}}
        result = req(data)
        self.assertIn("hatchling", result)
        self.assertIn("requests", result)
        self.assertEqual(result.count("sdk"), 1)

    def test_dynamic_dependencies_fail_explicitly(self):
        with self.assertRaises(ValueError):
            req({"project": {"dynamic": ["dependencies"]}})

if __name__ == "__main__":
    unittest.main()
