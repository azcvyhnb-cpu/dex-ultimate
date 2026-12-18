"""Compare Studio's Properties panel filters across local Windows Studio builds."""

import argparse
import hashlib
import json
import mmap
import os
import re
import struct
import sys
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parents[1] / ".tools/studio-properties"))
import capstone
from capstone.x86 import X86_OP_IMM, X86_OP_MEM, X86_REG_RIP


def number(data, offset):
    return struct.unpack_from("<I", data, offset)[0]


def pointer(data, offset):
    return struct.unpack_from("<Q", data, offset)[0]


def sections(data):
    header = number(data, 60)
    if data[header:header + 6] != b"PE\0\0d\x86":
        raise ValueError("Expected 64-bit Windows Studio")
    count = struct.unpack_from("<H", data, header + 6)[0]
    table = header + 24 + struct.unpack_from("<H", data, header + 20)[0]
    result = {}
    for index in range(count):
        name, _, start, length, pos = struct.unpack_from("<8s4I", data, table + 40 * index)
        if pos + length > len(data):
            raise ValueError("Incomplete Studio file")
        result[name.rstrip(b"\0")] = (start, data[pos:pos + length])
    return pointer(data, header + 48), result


def property_names(code, strings, writable):
    start, text = code
    pool, names = strings
    base, data = writable
    descriptors = {}
    candidates = re.compile(rb"\x4c\x8d\x0d(.{4}).{0,35}?\x48\x8d\x0d(.{4})\xe8", re.S)
    for hit in candidates.finditer(text):
        name = start + hit.end(1) + struct.unpack("<i", hit[1])[0] - pool
        target = start + hit.end(2) + struct.unpack("<i", hit[2])[0]
        if 0 <= name < len(names) and target >= base + len(data):
            label = names[name:name+96].split(b"\0")[0]
            if re.fullmatch(rb"[A-Za-z_]\w*", label):
                descriptors[target] = label.decode()
    return descriptors


def panels(image, strings, writable):
    pool, data = strings
    base, names = writable
    types = {}
    for hit in re.finditer(rb"\.\?AV(\w+)@(?:\w+@)*RBX@@\0", names):
        types[base + hit.start() - 16] = hit[1].decode()
    instance = next(key for key, name in types.items() if name == "Instance")
    locators = {}
    for hit in re.finditer(rb"\x01\0{11}", data):
        pos = hit.start()
        if pos + 24 >= len(data) or number(data, pos+20) != pool + pos:
            continue
        kind = number(data, pos + 12)
        if kind not in types:
            continue
        desc = number(data, pos+16) - pool
        if not 0 <= desc < len(data)-16:
            continue
        count, array = struct.unpack_from("<II", data, desc+8)
        array -= pool
        if 0 < count < 2048 and 0 <= array <= len(data) - count*4:
            for offset in struct.unpack_from(f"<{count}I", data, array):
                if pool <= offset <= pool+len(data)-4 and number(data, offset-pool) == instance:
                    locators[pool + pos] = types[kind]
                    break
    tables = {}
    for match in re.finditer(re.escape(struct.pack("<I", image >> 32)), data):
        pos = match.start() - 4
        if pos >= 0:
            kind = locators.get(pointer(data, pos) - image)
            if kind:
                tables[kind] = pos + 8
    return tables


class Filters:
    def __init__(self, data):
        self.image, parts = sections(data)
        self.code, self.text = parts[b".text"]
        self.pool, self.strings = parts[b".rdata"]
        self.base, self.data = parts[b".data"]
        self.names = property_names(parts[b".text"], parts[b".rdata"], parts[b".data"])
        self.tables = panels(self.image, parts[b".rdata"], parts[b".data"])
        self.decoder = capstone.Cs(capstone.CS_ARCH_X86, capstone.CS_MODE_64)
        self.decoder.detail = True

    def method(self, kind, index):
        return pointer(self.strings, self.tables[kind] + index * 8) - self.image

    def label(self, target):
        position = target - self.base
        if 0 <= position <= len(self.data) - 8:
            return self.names.get(pointer(self.data, position) - self.image)
        return self.names.get(target)

    def inspect(self, address, limit=4096):
        start = address - self.code
        if not 0 <= start < len(self.text):
            raise ValueError("Invalid Properties filter")
        operations, fields, categories = [], set(), set()
        literal = b""
        farthest = address
        for item in self.decoder.disasm(self.text[start:start+limit], address):
            op, operands = item.mnemonic, item.op_str
            if op == "int3":
                break
            if op in ("movabs", "cmp") and item.operands[-1].type == X86_OP_IMM:
                left, right = item.operands
                if op == "movabs" or left.type == X86_OP_MEM:
                    offset = 0 if op == "movabs" else left.mem.disp
                    value = right.imm
                    if 0 <= value < (1 << (8 * left.size)):
                        piece = value.to_bytes(left.size, "little")
                        if offset == 0:
                            literal = b""
                        if offset == len(literal) and piece.replace(b" ", b"").isalpha():
                            if literal:
                                categories.discard(literal.decode())
                            literal += piece
                            if len(literal) >= 4 and literal[:1].isupper():
                                categories.add(literal.decode())
            if "rip" in operands:
                target = item.address + item.size + item.disp
                name = self.label(target)
                if name:
                    fields.add(name)
                elif op == "lea" and self.pool <= target < self.pool + len(self.strings):
                    pos = target - self.pool
                    value = self.strings[pos:pos+64].split(b"\0")[0]
                    if re.fullmatch(rb"[A-Z][A-Za-z ]{2,50}", value):
                        name = value.decode()
                        categories.add(name)
                elif op in ("ucomiss", "comiss") and self.pool <= target <= self.pool + len(self.strings)-4:
                    name = str(number(self.strings, target-self.pool))
                operands = re.sub(r"\[rip[^]]*\]", f"[{name or '?'}]", operands)
            elif op.startswith("j") or op == "call":
                if item.operands[0].type == X86_OP_IMM:
                    destination = item.operands[0].imm
                    if op != "call" and address <= destination < address + limit:
                        farthest = max(farthest, destination)
                        operands = str(destination - address)
                    else:
                        operands = "external"
            operations.append((op, operands))
            if op == "ret" and item.address >= farthest:
                break
        digest = hashlib.sha256(json.dumps(operations).encode()).hexdigest()[:20]
        return {"signature": digest, "fields": sorted(fields), "categories": sorted(categories)}

    def locate(self):
        matches = []
        for index in range(96):
            location = self.method("Sound", index)
            if not self.code <= location < self.code + len(self.text):
                break
            if not {"PlaybackRegion", "LoopRegion"} <= set(self.inspect(location, 192)["fields"]):
                continue
            flex = self.inspect(self.method("UIFlexItem", index), 192)
            if {"GrowRatio", "ShrinkRatio"} <= set(flex["fields"]):
                matches.append(index)
        if len(matches) != 1:
            raise ValueError("Studio Properties checks could not be identified uniquely")
        return matches[0]

    def snapshot(self):
        index = self.locate()
        default = self.method("Instance", index)
        result = {}
        seen = {}
        for kind in sorted(self.tables):
            location = self.method(kind, index)
            if location == default and kind != "Instance":
                continue
            if location not in seen:
                seen[location] = self.inspect(location)
            result[kind] = seen[location]
        return result


ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT / ".tools/studio-properties.json"
REPORT = ROOT / ".build/studio-properties.json"


def changes(before, after):
    result = {}
    for name in sorted(before.keys() | after.keys()):
        previous = before.get(name, {})
        latest = after.get(name, {})
        if previous == latest:
            continue
        status = "changed" if previous and latest else ("added" if latest else "removed")
        result[name] = {"filter": status}
        for key in ("fields", "categories"):
            old = set(previous.get(key, []))
            new = set(latest.get(key, []))
            if old != new:
                result[name][key] = {"added": sorted(new-old), "removed": sorted(old-new)}
    return result


def write(path, data):
    path.parent.mkdir(exist_ok=True, parents=True)
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)


def check(studio=None, accept=False, update=False):
    if studio is None:
        if "LOCALAPPDATA" not in os.environ:
            return
        versions = Path(os.environ["LOCALAPPDATA"]) / "Roblox/Versions"
        studio = max(versions.glob("*/RobloxStudioBeta.exe"),
                     key=lambda p: p.stat().st_mtime_ns, default=None)
    if not studio:
        print("Studio Properties audit skipped. No Windows Studio installation found.")
        return
    with studio.open("rb") as stream, mmap.mmap(stream.fileno(), 0, access=mmap.ACCESS_READ) as data:
        identity = hashlib.sha256(data).hexdigest()
        filters = Filters(data)
        current = filters.snapshot()
    if len(current) < 50:
        raise ValueError("Incomplete Studio Properties scan")
    previous = json.loads(BASELINE.read_text(encoding="utf-8")) if BASELINE.exists() else None
    delta = changes(previous["filters"], current) if previous else {}
    source = ROOT / "src/Apps/Properties/Util/PropertyVisibility.lua"
    groups = re.findall(r'^\s*WhenCategory\("(\w+)", "([^"]+)"', source.read_text(encoding="utf-8"), re.M)
    missing = [f"{name}.{group}" for name, group in groups
               if group not in current.get(name, {}).get("categories", [])]
    report = {"studio": identity, "baseline": previous["studio"] if previous else None,
              "changes": delta, "unconfirmedGroups": missing}
    from extract_studio_properties import generate
    config = studio.parent.parent.parent / "ClientSettings/StudioAppSettings.json"
    settings = json.loads(config.read_text(encoding="utf-8-sig")) if config.exists() else {}
    original = source.read_text(encoding="utf-8")
    updated, coverage = generate(filters, current, original, settings)
    report["coverage"] = coverage
    report["generatedChanges"] = updated != original
    report["settingsAvailable"] = bool(settings)
    write(REPORT, report)
    if update and report["generatedChanges"]:
        if not settings:
            raise ValueError("Studio app settings unavailable. Keeping previous visibility rules.")
        temporary = source.with_suffix(".tmp")
        temporary.write_text(updated, encoding="utf-8", newline="\n")
        temporary.replace(source)
        print("Updated generated Studio visibility rules.")
    if not previous or accept:
        write(BASELINE, {"studio": identity, "filters": current})
        print("Recorded local Studio Properties baseline.")
    print(f"Studio Properties audit: {len(current)} class filters, {len(groups)-len(missing)}/{len(groups)} category names found.")
    if delta or missing:
        print("Review Studio Properties changes in .build/studio-properties.json:",
              ", ".join([*delta, *missing]))
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--studio", type=Path, help="Path to RobloxStudioBeta.exe")
    parser.add_argument("--accept", action="store_true", help="Keep this version as the comparison baseline")
    parser.add_argument("--update", action="store_true", help="Regenerate supported property filters")
    args = parser.parse_args()
    check(args.studio, args.accept, args.update)
