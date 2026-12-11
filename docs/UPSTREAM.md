# Upstream provenance

Reference clones were fetched on 2026-12-10. The app packages the notices
in its Resources/licenses directory. Settings opens that directory.

- [Atticus, b2b8fc5a2356e97a725f7a38ece09d7b5ad046f9](https://github.com/SaarthurR/atticus-mac/tree/b2b8fc5a2356e97a725f7a38ece09d7b5ad046f9).
  MIT, copyright 2026 SaarthurR. Copied ui/orbs.js and ui/tokens.css.
  Adapted the card, header, composer, microphone, timing and orb integration
  from ui/ui.html. Sources/App.swift adapts the WebKit resource loader and
  dark HUD material in Atticus.swift. ION uses a regular application window,
  a restricted message handler, a smaller control set and native Settings.
  The app icon is generated separately by scripts/icon.swift.
  See licenses/Atticus.txt, licenses/Plip.txt and licenses/thinking-orbs.txt.
- [Clover, 6a61800f0ce7f9aa47696c81ffae052e41605138](https://github.com/joinhackyard/clover/tree/6a61800f0ce7f9aa47696c81ffae052e41605138).
  MIT, copyright 2026 Hackyard. Sources/Intelligence.swift adapts the Ollama
  preset, text message normalization, chat payload and whole-response handling
  from clover_engine.py to Swift URLSession. It uses one loopback endpoint,
  rejects redirects and ignores tool calls. See licenses/Clover.txt and
  licenses/Clover-notices.md.

Review changes against these pins before upgrading. Run the packaged overlay
test and command fixtures after replacing assets or changing provider parsing.

## AION 0.3 interface

The pinned Atticus ui.html, settings.html, i18n.js, orbs.js and tokens.css
are copied byte-for-byte. The native loader injects the licensed assets,
the AION product name, a restrictive content policy, and separate bridge
scripts. The original settings navigation, panels and orb modes are used.
Unported services have disabled controls. The bridge accepts only AION's
supported actions and settings. The original shell, agent runner,
credentials, updater and login items are not shipped.
