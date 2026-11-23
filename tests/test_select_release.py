import importlib.util
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from types import SimpleNamespace

spec = importlib.util.spec_from_file_location('select_release', Path(__file__).resolve().parents[1] / 'scripts/select_release.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def release(tag='v0.46.0', **changes):
    data = dict(tag_name=tag, draft=False, prerelease=False,
                assets=[dict(name='ComfyUI_windows_portable_nvidia.7z', state='uploaded')])
    data.update(changes)
    return data


class SelectionTests(unittest.TestCase):
    def run_selection(self, api_value, env=None, check=None):
        with tempfile.TemporaryDirectory() as tmp:
            output = Path(tmp) / 'out'
            values = dict(PYTHON_VERSION='3.13', CUDA_FLAVOR='cu130', GITHUB_EVENT_NAME='workflow_dispatch',
                          GITHUB_RUN_ID='123', GITHUB_RUN_ATTEMPT='1', GITHUB_REPOSITORY='owner/repo',
                          GITHUB_OUTPUT=str(output))
            values.update(env or {})
            with patch.dict(os.environ, values, clear=True), patch.object(module, 'gh_json', return_value=api_value), patch.object(module.subprocess, 'run', return_value=check):
                module.main()
            return output.read_text()

    def test_skip_prerelease_draft_and_missing_or_uploading_windows(self):
        candidates = [release('v0.50.0', prerelease=True), release('v0.49.0', draft=True),
                      release('v0.48.0', assets=[]),
                      release('v0.47.0', assets=[dict(name='ComfyUI_windows_portable_nvidia.7z', state='new')]), release()]
        self.assertIn('tag=v0.46.0\n', self.run_selection(candidates))

    def test_explicit_tag_still_requires_stable_windows(self):
        with self.assertRaises(SystemExit):
            self.run_selection(release(prerelease=True), {'REQUESTED_TAG': 'v0.46.0'})

    def test_reject_shell_input(self):
        with self.assertRaises(SystemExit):
            self.run_selection(release(), {'REQUESTED_TAG': 'v0.46.0; echo bad'})

    def test_manual_rebuild_gets_unique_tag(self):
        self.assertIn('release_tag=linux-v0.46.0-cu130-py3.13-build123-1\n', self.run_selection([release()]))

    def test_scheduled_published_release_is_skipped(self):
        result = self.run_selection([release()], {'GITHUB_EVENT_NAME': 'schedule'}, SimpleNamespace(returncode=0, stdout=json.dumps({'draft': False}), stderr=''))
        self.assertIn('build=false\n', result)

    def test_scheduled_404_builds(self):
        result = self.run_selection([release()], {'GITHUB_EVENT_NAME': 'schedule'}, SimpleNamespace(returncode=1, stdout='', stderr='HTTP 404'))
        self.assertIn('build=true\n', result)

    def test_api_failure_does_not_look_like_new_release(self):
        with self.assertRaises(SystemExit):
            self.run_selection([release()], {'GITHUB_EVENT_NAME': 'schedule'}, SimpleNamespace(returncode=1, stdout='', stderr='HTTP 403'))


if __name__ == '__main__':
    unittest.main()
