#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
codesign --verify --strict --all-architectures dist/Zuno.app
python3 scripts/check-clover.py --dry-run 'open GitHub'
(
    cd vendor/clover
    python3 -m unittest tests.test_00_config tests.test_engine tests.test_dictation tests.test_audio_native
)
codesign --verify --strict --all-architectures dist/Zuno.app
