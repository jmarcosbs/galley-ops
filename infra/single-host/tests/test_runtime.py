"""Runtime rendering must fail closed and preserve literal secret values."""
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("runtime", ROOT / "scripts/render-runtime.py")
runtime = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runtime)


class RuntimeTests(unittest.TestCase):
    def payload(self):
        return json.loads((ROOT / "runtime.example.json").read_text())

    def prepare(self, directory, payload):
        origins = {key: payload["compose"][key] for key in ("NEXT_PUBLIC_API_BASE_URL", "NEXT_PUBLIC_WS_BASE_URL")}
        (directory / "build-origins.json").write_text(json.dumps(origins))

    def test_files_are_private_and_no_values_are_printed(self):
        with tempfile.TemporaryDirectory() as name:
            directory = Path(name)
            payload = self.payload()
            self.prepare(directory, payload)
            runtime.render(payload, directory, "registry/service:release", "registry/frontend:release")
            for filename in (".env", "service.env"):
                self.assertEqual((directory / filename).stat().st_mode & 0o077, 0)

    def test_origin_mismatch_does_not_write_env_files(self):
        with tempfile.TemporaryDirectory() as name:
            directory = Path(name)
            payload = self.payload()
            self.prepare(directory, payload)
            payload["compose"]["NEXT_PUBLIC_API_BASE_URL"] = "https://other.example.com"
            with self.assertRaises(ValueError):
                runtime.render(payload, directory, "service:release", "frontend:release")
            self.assertFalse((directory / ".env").exists())

    def test_missing_password_does_not_write_env_files(self):
        with tempfile.TemporaryDirectory() as name:
            directory = Path(name)
            payload = self.payload()
            del payload["compose"]["POSTGRES_PASSWORD"]
            with self.assertRaises(ValueError):
                runtime.render(payload, directory, "service:release", "frontend:release")
            self.assertFalse((directory / ".env").exists())

    def test_rejects_arbitrary_compose_control_settings(self):
        with tempfile.TemporaryDirectory() as name:
            payload = self.payload()
            payload["compose"]["COMPOSE_FILE"] = "/tmp/other-compose.yaml"
            with self.assertRaises(ValueError):
                runtime.render(payload, Path(name), "service:release", "frontend:release")

    def test_bad_json_is_not_echoed_by_cli(self):
        with tempfile.TemporaryDirectory() as name:
            process = subprocess.run(
                ["python3", str(ROOT / "scripts/render-runtime.py"), name, "service:r", "frontend:r"],
                input='{"service": "VERY-PRIVATE-BROKEN-JSON', text=True, capture_output=True,
            )
            self.assertNotEqual(process.returncode, 0)
            self.assertNotIn("VERY-PRIVATE", process.stdout + process.stderr)

    def test_existing_secret_references_are_resolved_at_deploy_time(self):
        payload = {"compose": {}, "service": {}, "sources": [
            {"id": "db", "section": "compose", "key": "POSTGRES_PASSWORD", "json_key": "password"},
            {"id": "business", "section": "service", "all": True},
            {"id": "fiscal", "section": "service", "all": True, "uppercase": True},
        ]}
        values = {"db": '{"password":"fresh-password"}', "business": '{"GENERAL_CHAT_ID":"test-chat"}', "fiscal": '{"token_homologacao":"000001"}'}
        result = runtime.resolve_sources(payload, values.__getitem__)
        self.assertEqual(result["compose"]["POSTGRES_PASSWORD"], "fresh-password")
        self.assertEqual(result["service"]["TOKEN_HOMOLOGACAO"], "000001")
        self.assertEqual(result["service"]["GENERAL_CHAT_ID"], "test-chat")

    def test_secret_source_cannot_write_arbitrary_sections(self):
        with self.assertRaises(ValueError):
            runtime.resolve_sources({"sources": [{"id": "secret", "section": "files"}]}, lambda _: "unused")

    def test_single_quotes_dollars_and_multiline_pem_round_trip(self):
        # Compose config does not require a running Docker Engine.
        values = {
            "SECRET": "don't-expand-$NOT_A_REAL_VAR",
            "COMPLEX": "ends\\",
            "UNICODE": "Florianópolis",
            "ESCAPES": "line\\n dollar$$ quote\" apostrophe'",
            "PEM": "-----BEGIN TEST-----\nABC/123+=\n-----END TEST-----\n",
        }
        with tempfile.TemporaryDirectory() as name:
            directory = Path(name)
            (directory / "service.env").write_text(runtime.dotenv(values))
            (directory / "compose.yaml").write_text('services:\n  check:\n    image: busybox\n    env_file: service.env\n')
            process = subprocess.run(
                ["docker", "compose", "--project-directory", str(directory), "config", "--format", "json"],
                text=True, capture_output=True, timeout=30,
            )
            self.assertEqual(process.returncode, 0, process.stderr)
            # Config output escapes dollars so its serialized model can be parsed again.
            actual = json.loads(process.stdout)["services"]["check"]["environment"]
            self.assertEqual({k: v.replace("$$", "$") for k, v in actual.items()}, values)


if __name__ == "__main__":
    unittest.main()
