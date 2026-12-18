[Dex Explorer](README.md) / Building

# Building Dex Explorer

You need Git and Python 3. The MCP server has its own [Node.js setup](docs/mcp/SETUP.md).

## Build from source

```powershell
git clone https://github.com/wooxps/dex-explorer.git
cd dex-explorer
python build.py build
```

The build writes `out.lua` by default. Run `python build.py output` to see the output path or pass a new path to change it.

Run `python build.py` for the builder menu, or open `build.bat` on Windows.

## Development commands

Run these from the repo root:

| Command | Action |
| :--- | :--- |
| `python build.py build` | Build `out.lua`. |
| `python build.py watch` | Rebuild when a source file changes. Press Ctrl+C to stop. |
| `python build.py test` | Run the Luau tests and check the loader. |
| `python build.py check` | Check Luau compilation. |
| `python build.py format --check` | Check formatting without changing files. |
| `python build.py lint` | Check for common code errors. |
| `python build.py setup` | Install Luau, StyLua, and Selene under `.tools/bin`. |

The test command downloads Luau if needed. Tool versions are listed in [tools.lock.json](tools.lock.json).

## Source layout

| Path | Contents |
| --- | --- |
| [main.lua](main.lua) | Startup, settings, and the tool menu |
| [src/Apps](src/Apps) | Dex tools |
| [src/Shared](src/Shared) | Shared UI and runtime code |
| [src/Runtime](src/Runtime) | Hosted loader |
| [mcp](mcp) | Dex MCP server |
| [tests](tests) | Tests and fixtures |

Each `.lua` file under `src` needs a unique filename. The loader uses that name, without the extension, as the module name.

Run `python scripts/package_runtime.py` to generate the hosted files in `dist/github`. This also updates the root `manifest.json`.

## Performance reports

To rerun the README comparison with original Dex:

```powershell
python build.py setup --tools luau
python tests/benchmark_dex.py
```

The benchmark downloads two source files from a fixed original Dex commit and compares their search and syntax coloring functions with the local source. It checks that both searches return the same objects and saves the measurements to `.build/original-dex-benchmark.json`. Use `--runs` to change the sample count or `--luau` to choose a Luau executable.

For a comparison between the two recent Dex Explorer search builds, run `python tests/benchmark_explorer_scan.py`. That saves `.build/explorer-scan-benchmark.json` and accepts `--before` and `--after` commit references. A shallow clone needs both commits fetched first.

To inspect performance in a running Dex session:

```luau
getgenv().DexPlus.Main.Performance.Snapshot()
```

The report contains Dex counters and recent slow frames. Frame timings cover the whole Roblox client.

## Publishing

To publish to `wooxps/dex-explorer`, sign in through Git Credential Manager with an account that has push access, then run:

```powershell
python scripts/publish_github.py --publish --message "Update Dex"
```

The script runs the tests and commits the source. It then updates `loader.lua` to use that commit and pushes `main`.

If you're only editing docs, commit and push normally.

## Studio property visibility

Dex uses the rules in `src/Apps/Properties/Util/PropertyVisibility.lua`. The `StudioFilters` function is generated. Handwritten conditions outside it cover cases that need extra context. Specific field rules take precedence over category defaults. If a category is missing, Dex uses fallback field names.

On Windows the publisher can regenerate supported conditions from a local Studio installation before packaging. Set up the optional decoder once.

```powershell
python -m pip install --target .tools/studio-properties capstone==5.0.9
python scripts/check_studio_properties.py
```

The scan reads the Studio file and matching display settings locally. It does not launch Studio. It compares the installed filters against `.tools/studio-properties.json` and writes a per-class report to `.build/studio-properties.json`. Use `--studio` to select a particular RobloxStudioBeta.exe. The first scan records a baseline. Later scans keep that baseline until you run the command with `--accept`.

Use `python scripts/check_studio_properties.py --update` to refresh the generated block. The same operation runs during Windows publishing. Check a change with `python tests/studio_properties_checks.py` and `python tests/properties_view_checks.py`. Other platforms can build from the checked-in Luau without Studio or Capstone.

A generated entry can include unresolved fields. Inspect its `review` list and any unknown flag values. The decoder recognizes specific comparisons and uses reviewed mappings for controller names, enum values and class aliases. It cannot infer every helper function, feature rollout or new controller automatically. Signatures can change with compiler updates. Unrecognized changes to existing conditional rules require review. If extraction fails the publisher prints a warning and retains the existing rules.

## Workspace files

Dex Explorer keeps its settings in `dex-explorer/settings.json` inside the executor workspace. Plugins, macros, layouts, and caches also live under `dex-explorer/`.

<details>
<summary>Migrating from an older version</summary>

To move your Dex Explorer data from the old `dex/` folder:

1. Close Dex and copy the files you want to keep into `dex-explorer/`.
2. Put `.dexplugin` files in `dex-explorer/plugins/`, then install them from the menu.
3. If you have a settings backup from Dex Explorer, copy it to `dex-explorer/settings.json` while Dex is closed.

If an older Dex build gives a `ShowAttributes` error, close Roblox and rename `DexSettings.json` in the executor workspace to `DexSettings.backup.json`. Start the older Dex again to use its defaults.

</details>

## Licenses

- [Luau](docs/LUAU-LICENSE.txt)
- [UniversalSynSaveInstance](docs/USSI-LICENSE.txt)
- [React Lua](src/Packages/React/THIRD_PARTY_NOTICES.md)
- [Luau RegEx](src/Packages/Regex/LICENSE)

---

[Readme](README.md) · [User guide](docs/USAGE.md) · [Plugins](docs/PLUGINS.md) · [Dex MCP](docs/mcp/SETUP.md)
