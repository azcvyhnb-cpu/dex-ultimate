# Dex Ultimate v1.0

Unified, modular, studio-grade **Roblox Explorer, Script Analyzer, RuStudio Exporter, Plugin Store & AI Bridge Suite** combining the strongest engineering components from all major open-source Dex families into one clean, tested, extensible repository.

## Architecture & What Was Merged

| Component | Source Heritage | Upgrade in Dex Ultimate |
| --- | --- | --- |
| **Core Explorer / React / Parser / Properties** | `wooxps/dex-explorer` (latest) | Full React + `LuauParser` + `EditorRegex` + `AssetManager` + `LightClassIcons` + `PropertyDropdown`, `PropertyFontFace`, `PropertySoundPreview`, `PropertyVisibility` (182+ core modules). |
| **Native RuStudio XML (`.rbxmx`) Save Pipeline** | Custom Dex Ultimate (`ExplorerFileActions.lua`) | Save to File now defaults to clean RuStudio-ready XML (`.rbxmx`), strips README scripts & bloated `PhysicsData`/`PhysicalConfigData` blobs, and keeps explicit `.rbxm` binary export with zero runtime monkey-patching. |
| **UAI v4.2.2 AI Reliability Harness** | Project UAI (`schema.lua`, `context.lua`) | New `src/Apps/AIBridge/Services/BridgeUAIHarness.lua` + `ultimate.uai-inspector.dexplugin`: JSON repair (`outsideStrings`, balanced-brace slice, trailing commas, Python literals, truncated recovery), recursive schema validation + lossless coercion, UTF-8/Thai token estimation, tool-pairing repair, and exchange-safe context compaction. |
| **Script Analysis & Flowchart Engine** | `OpenDex` (`ScriptAnalysis.lua`) | Built-in `ultimate.script-analysis.dexplugin`: pure-Luau parser, Outline, Call Graph, static Remote call scanner, and layered Flowchart graph builder (`Ctrl+Alt+A`). |
| **Token-Safe Luau Formatter** | `NewDex` (`Lexer.luau` + `Format.luau`) | Built-in `ultimate.luau-formatter.dexplugin`: Beautify & Minify preserving all strings and comments (`Ctrl+Alt+B` in Script Editor). |
| **OKLAB / OKLCH Color & WCAG Contrast Suite** | `EthosDex` (`colorSpace` + `contrast`) | Built-in `ultimate.color-tools.dexplugin`: sRGB/Linear/XYZ/OKLAB/OKLCH converter + live WCAG AA/AAA contrast ratio checker. |
| **Global Command Palette** | `OpenDex` (`CommandPalette.lua`) | Built-in `ultimate.command-palette.dexplugin`: instant searchable launcher across all Dex apps & actions (`Ctrl+Alt+P`). |
| **GotoNext Sequential Navigator** | `gotopartnext.iy` | Built-in `ultimate.gotopartnext.dexplugin`: navigate Parts/Models/Folders sequentially with prefix filter, delay, start/stop & logs. |
| **Plugin Store Browser (486 Plugins Indexed)** | `plugin-store` | Built-in `ultimate.plugin-store.dexplugin` + `plugins/iy-catalog.json`: instant search across 486 community IY plugins with filename copy & safety-review reminder. |
| **MCP Executor Adapters & Token Optimization** | Alt `dex-explorer` fork (`mcp/`) | Merged `mcp/src/executor-adapters.mjs`, `mcp/tests/executor-adapters.test.mjs`, and `mcp/tests/token-optimization.test.mjs`. |

## Quick Build & Verification

```bash
# 1. Build core Dex Ultimate bundle (out.lua)
python3 build.py build

# 2. Rebuild all 7 .dexplugin packages -> plugins/dist/
node plugins/build_plugins.mjs

# 3. Verify MCP server + tests
cd mcp && npm test
```

## Installing Built-in Plugins

Copy any `.dexplugin` file from `plugins/dist/` into `dex-explorer/plugins` in your workspace, then open **Dex Menu → Plugins → +** to review, install, and enable.

## Credits & Heritage

Built on `wooxps/dex-explorer` (MIT). Incorporates modular contributions and designs inspired by `OpenDex`, `NewDex`, `EthosDex`, `DexPlusPlus`, `plugin-store`, `gotopartnext.iy`, and Project UAI v4.2.2. Review all plugin sources before enabling.
