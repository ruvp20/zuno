# Development checkpoint

The first local command slice parses an app-open request, resolves the target
from installed bundles, and uses AppKit for launch and verification. The JSON
receipt contains the skill, target file URL, and status. The CLI has no
upstream runtime, telemetry, updater, model, or provider dependency.

## Verification

Host reported Apple Silicon, macOS 27.2.1, and Swift 6.4.2.

- README build command passed with a macOS 26 deployment target.
- Dry runs of `open Search` and `bring up Search browser` both resolved
  the installed Search bundle. `open Safari` resolved Safari through the
  system Cryptex.
- Dry runs of `search for Safari` and `open /bin/sh` returned errors.
- `open TextEdit` returned a verified launch receipt outside the tool sandbox.
  The sandboxed attempt failed with a macOS launch error.
- Pinned Atticus type-checked at the macOS 26 deployment target with warnings.
  Its scratch-config and onboarding suite reported 22 cases with one skip:
  `CLANG_MODULE_CACHE_PATH=<scratch>/swift-cache python3 -m unittest tests.test_00_config tests.test_onboarding_copy`.
- Pinned Clover `python3 -m unittest tests.test_engine` passed 16 tests
  with loopback enabled for its mock HTTP server.

## Pending

Atticus runtime build and visual baseline, voice input, and overlay integration
are pending. The typed launch slice has no separate approval engine, compound
planner, app aliases, file skills, Spotify integration, or provider adapter yet.
Live launch was verified for TextEdit. Search and Safari were tested in dry-run
mode. Connect the Atticus submission bridge only after disabling inherited
execution, updater, and telemetry paths.
