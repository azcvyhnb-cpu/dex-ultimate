import { readdirSync, readFileSync, writeFileSync, mkdirSync, statSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = dirname(fileURLToPath(import.meta.url));
const srcDir = join(root, "src");
const distDir = join(root, "dist");
mkdirSync(distDir, { recursive: true });

const MAX_SOURCE_BYTES = 512 * 1024;
const catalog = [];

for (const name of readdirSync(srcDir).sort()) {
  const dir = join(srcDir, name);
  if (!statSync(dir).isDirectory()) continue;
  const manifest = JSON.parse(readFileSync(join(dir, "plugin.json"), "utf8"));
  const source = readFileSync(join(dir, "main.luau"), "utf8");
  const bytes = Buffer.byteLength(source, "utf8");
  if (bytes === 0 || bytes > MAX_SOURCE_BYTES) {
    throw new Error(`${name}: source bytes ${bytes} out of range (1..${MAX_SOURCE_BYTES})`);
  }
  if (manifest.schema !== 1 || !manifest.id || !manifest.name || !manifest.version) {
    throw new Error(`${name}: invalid plugin manifest`);
  }
  manifest.source = source;
  const outName = `${manifest.id}.dexplugin`;
  writeFileSync(join(distDir, outName), JSON.stringify(manifest, null, 2) + "\n");
  catalog.push({
    id: manifest.id,
    name: manifest.name,
    version: manifest.version,
    author: manifest.author || "",
    description: manifest.description || "",
    file: `dist/${outName}`,
    sourceBytes: bytes,
    startup: Boolean(manifest.startup),
  });
  console.log(`[OK] ${outName} (${bytes.toLocaleString()} B source)`);
}

writeFileSync(join(root, "catalog.json"), JSON.stringify({ schema: 1, count: catalog.length, plugins: catalog }, null, 2) + "\n");
console.log(`Built ${catalog.length} Dex Ultimate .dexplugin package(s) -> plugins/dist/`);
