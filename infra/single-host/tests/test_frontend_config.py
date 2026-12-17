import importlib.util
import unittest
from pathlib import Path

path = Path(__file__).resolve().parents[1] / "scripts" / "frontend-config.py"
spec = importlib.util.spec_from_file_location("frontend_config", path)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class FrontendConfigTests(unittest.TestCase):
    def test_accepts_public_branding(self):
        value = {"NEXT_PUBLIC_BRAND_NAME": "Restaurante Marinheiros"}
        self.assertEqual(module.public_config(value), value)

    def test_rejects_unexpected_secrets(self):
        with self.assertRaises(ValueError):
            module.public_config({"OPENAI_API_KEY": "example"})

    def test_rejects_non_string_values(self):
        with self.assertRaises(ValueError):
            module.public_config({"NEXT_PUBLIC_BRAND_NAME": 42})
