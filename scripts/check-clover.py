#!/usr/bin/env python3
"""Check Zuno's packaged worker without running an app or loading personal settings."""
import importlib.util
import os
import plistlib
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

app = Path(__file__).resolve().parents[1] / 'dist' / 'Zuno.app'
contents = app / 'Contents'
resources = contents / 'Resources'
with (contents / 'Info.plist').open('rb') as info_file:
    info = plistlib.load(info_file)
assert info['CFBundleDisplayName'] == info['CFBundleExecutable'] == 'Zuno'
assert info['CFBundleIdentifier'] == 'com.ruvp20.ion'
assert info['LSUIElement']
assert (resources / 'ui' / 'settings.html').read_text().count('Zuno') > 3
assert (resources / 'ui' / 'orbs.js').is_file()
assert info['CFBundleIconFile'] == 'Zuno.icns'
assert (resources / 'Zuno.icns').is_file()
assert (resources / 'Zuno.png').is_file()
assert 'data:image/png;base64,' in (resources / 'ui' / 'settings.html').read_text()
assert (resources / 'sounds' / 'Pip.wav').is_file()
assert 'Hackyard' in (resources / 'LICENSE').read_text()

request = ' '.join(sys.argv[1:]) or 'open GitHub'
if request.startswith('--dry-run '):
    request = request.removeprefix('--dry-run ')
with tempfile.TemporaryDirectory(prefix='zuno-fixture-') as config:
    os.environ['ZUNO_DIR'] = config
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(resources))
    spec = importlib.util.spec_from_file_location('clover', resources / 'clover.py')
    worker = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(worker)
    assert worker.DIR == config
    assert worker.plain('Hey Zuno, could you open Chrome please?') == 'open chrome'
    installed = {'Google Chrome', 'GitHub Desktop', 'Notes'}
    with patch.object(worker, 'installed_apps', return_value=installed):
        assert worker.app_named('GitHub') == worker.app_named('geethub dekstop') == 'GitHub Desktop'
        assert worker.app_heard('chrime') == 'Google Chrome'
        assert worker.app_named('Chrome history') is None
        assert worker.app_heard('/bin/bash') is None
    with patch.object(worker, 'screens', return_value=[('Fixture', 0, 0, 640, 480, True)]), \
         patch.object(worker, 'pref', return_value=False), patch.object(worker.subprocess, 'run') as run:
        run.return_value.returncode = 77
        assert worker.look() == []
        run.assert_called_once()
        assert run.call_args.args[0][:3] == [worker.APP, '--look', '1']
        assert not Path(run.call_args.args[0][3]).exists()
        def capture(args, **kwargs):
            Path(args[3]).write_bytes(b'fixture')
            return worker.subprocess.CompletedProcess(args, 0, stdout='')
        run.side_effect = capture
        shots = worker.look()
        assert len(shots) == 1 and Path(shots[0][0]).read_bytes() == b'fixture'
        Path(shots[0][0]).unlink()
    print('Screen worker passed the denied and successful capture fixtures')
    with patch.object(worker, 'ask_user', side_effect=AssertionError('Unexpected prompt')), \
         patch.object(worker, 'free_focus'), patch.object(worker.subprocess, 'run') as run:
        # Read the actual installed app catalog first, ahead of the mocked launch.
        apps = worker.installed_apps()
        with patch.object(worker, 'installed_apps', return_value=apps):
            run.return_value.returncode = 0
            result = worker.fast(request)
            if not result:
                raise SystemExit('Clover did not resolve the local request: ' + request)
            args = run.call_args.args[0]
            assert args[:2] == ['open', '-a']
            print('Dry run resolved', repr(request), 'to', args[2])
print('Zuno bundle, isolated worker, brand, and app matching passed')
