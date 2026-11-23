"""Select a stable upstream release with the NVIDIA Windows portable asset."""
import json
import os
import re
import subprocess


def gh_json(endpoint):
    return json.loads(subprocess.check_output(['gh', 'api', endpoint], text=True))


def eligible(release):
    return (
        not release['draft'] and not release['prerelease']
        and any(a['name'] == 'ComfyUI_windows_portable_nvidia.7z'
                and a.get('state') == 'uploaded' for a in release['assets'])
    )


def main():
    requested = os.environ.get('REQUESTED_TAG', '').strip()
    if requested:
        if not re.fullmatch(r'v\d+\.\d+\.\d+(?:[.-][A-Za-z0-9.-]+)?', requested):
            raise SystemExit('版本号格式错误，例如 v0.46.0')
        release = gh_json(f'repos/Comfy-Org/ComfyUI/releases/tags/{requested}')
        if not eligible(release):
            raise SystemExit('所选版本不是已上传 NVIDIA Windows 包的正式 Release')
    else:
        releases = gh_json('repos/Comfy-Org/ComfyUI/releases?per_page=100')
        release = next((r for r in releases if eligible(r)), None)
        if release is None:
            raise SystemExit('没有找到带 NVIDIA Windows 包的正式 Release')
    tag = release['tag_name']
    if not re.fullmatch(r'v\d+\.\d+\.\d+(?:[.-][A-Za-z0-9.-]+)?', tag):
        raise SystemExit(f'不支持的上游 tag: {tag!r}')
    py = os.environ['PYTHON_VERSION']
    cuda = os.environ['CUDA_FLAVOR']
    base = f'linux-{tag}-{cuda}-py{py}'
    manual = os.environ.get('GITHUB_EVENT_NAME') == 'workflow_dispatch'
    if manual:
        release_tag = f'{base}-build{os.environ["GITHUB_RUN_ID"]}-{os.environ["GITHUB_RUN_ATTEMPT"]}'
        build = True
    else:
        release_tag = base
        # A 404 means a new build; authentication/network/API errors must fail.
        check = subprocess.run(
            ['gh', 'api', f'repos/{os.environ["GITHUB_REPOSITORY"]}/releases/tags/{base}'],
            capture_output=True, text=True)
        if check.returncode and 'HTTP 404' not in check.stderr:
            raise SystemExit(check.stderr)
        build = check.returncode != 0 or json.loads(check.stdout).get('draft', False)
    with open(os.environ['GITHUB_OUTPUT'], 'a') as out:
        out.write(f'tag={tag}\nrelease_tag={release_tag}\nbuild={str(build).lower()}\n')
    print(f'Official: {tag}; release: {release_tag}; build: {build}')


if __name__ == '__main__':
    main()
