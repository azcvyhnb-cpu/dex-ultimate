# Dex Explorer Rust MCP v2.2.0 (`dex-explorer-rust-mcp`)

**100% Drop-In Wire-Compatible, Zero-Dependency Native ARM64 Rust MCP Server & RuStudio-Ready Loader** for [wooxps/dex-explorer](https://github.com/wooxps/dex-explorer).

## What's New in v2.2.0
- **RuStudio-Ready `.rbxmx` XML SaveInstance Optimizer (Built into `loader.lua`)**:
  - Automatically configures UniversalSynSaveInstance to export clean XML (`.rbxmx` / `.rbxlx`) with `Binary = false`, `ReadMe = false`, `IgnoreDefaultProperties = true`, `RemovePlayerCharacters = true`, and strips heavy `PhysicsData`/`PhysicalConfigData` binary blobs — matching Studio XML schema cleanly while keeping all `dex-explorer` SHA-256 module integrity checks intact.
- **Delta Android WebSocket HTTP-Tunnel (`/bridge/http-tunnel`)**:
  - Connects 100% natively on Delta Android (`0.97 ms` live WS round-trip, `4.35 MB` RAM, `147` MCP tools).

## Run in Roblox (Delta Android & Desktop)
```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/azcvyhnb-cpu/dex-explorer-rust-mcp/main/loader.lua"))()
```
Then call `dex_create_pairing` in Antigravity / Codex / Claude Desktop and click **Paste & Connect** inside **Dex → Dex MCP → Connection**.
