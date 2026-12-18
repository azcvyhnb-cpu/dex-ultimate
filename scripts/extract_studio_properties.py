"""Recover data-only visibility rules from Windows Studio's Properties filters."""

import json
import re
import struct
from collections import defaultdict
from dataclasses import dataclass

from capstone.x86 import X86_OP_IMM, X86_OP_MEM, X86_REG_RIP

ALIASES = {
    "AngularVelocityActuator": "AngularVelocity", "CustomParticleEmitter": "ParticleEmitter",
    "GuiImageButton": "ImageButton", "GuiTextButton": "TextButton", "GuiLayerCollector": "LayerCollector",
    "ModelInstance": "Model", "MegaClusterInstance": "Terrain", "SpecialShape": "SpecialMesh",
    "StarterGuiService": "StarterGui", "StarterPlayerService": "StarterPlayer", "IkControl": "IKControl",
    "ChatService": "Chat", "DecalTexture": "Texture",
}

CONTENT_NAMES = {
    "SoundId": "AudioContent", "Asset": "AudioContent", "Graphic": "TextureContent",
    "SkyboxBk": "SkyboxBackContent", "SkyboxDn": "SkyboxDownContent", "SkyboxFt": "SkyboxFrontContent",
    "SkyboxLf": "SkyboxLeftContent", "SkyboxRt": "SkyboxRightContent", "SkyboxUp": "SkyboxUpContent",
}

ACTUATORS = ("None", "Motor", "Servo")
SCALE = ("Stretch", "Slice", "Tile", "Fit", "Crop")
RELATIVE = ("Attachment0", "Attachment1", "World")
SLIDING = {"Limits": "LimitsEnabled", "Motor": "ActuatorType", "Servo": "ActuatorType"}
CATEGORY_KEYS = {
    "HingeConstraint": SLIDING, "SlidingBallConstraint": SLIDING,
    "CylindricalConstraint": {"Angular" + group: "Angular" + key for group, key in SLIDING.items()},
    "RopeConstraint": {"Winch": "WinchEnabled"},
    "BallSocketConstraint": {"Limits": "LimitsEnabled", "TwistLimits": "TwistLimitsEnabled"},
    **{kind + "Constraint": {"Limits": "LimitsEnabled"} for kind in ("Rod", "Spring", "TorsionSpring", "Universal")},
}
BINDINGS = {
    "Sound": {"PlaybackRegion": "PlaybackRegionsEnabled", "LoopRegion": "PlaybackRegionsEnabled"},
    "Humanoid": {"JumpPower": "UseJumpPower", "JumpHeight": "UseJumpPower"},
    "StarterPlayer": {"CharacterJumpPower": "CharacterUseJumpPower", "CharacterJumpHeight": "CharacterUseJumpPower"},
    "GuiBase2d": {f"SelectionBehavior{x}": "SelectionGroup" for x in ("Left", "Right", "Up", "Down")},
    "UIFlexItem": {"GrowRatio": "FlexMode", "ShrinkRatio": "FlexMode"},
    "LineForce": {"MaxForce": "InverseSquareLaw"},
    "DragDetector": {"TrackballRollFactor": "DragStyle", "TrackballRadialPullFactor": "DragStyle"},
    "UIDragDetector": {"DragAxis": "DragStyle"},
    "VideoPlayer": {"AutoPlayInStudio": "AutoLoadInStudio"},
    "SurfaceGui": {"CanvasSize": "SizingMode", "PixelsPerStud": "SizingMode"},
    "Lighting": {"ShadowSoftness": "LightingStyle"},
    "ParticleEmitter": {"ShapePartial": "Shape"},
    **{kind: {"TileSize": "ScaleType", "SliceCenter": "ScaleType", "SliceScale": "ScaleType"}
       for kind in ("ImageButton", "ImageLabel", "VideoDisplay")},
}
DOMAINS = {
    "FlexMode": ("None", "Grow", "Shrink", "Fill", "Custom"),
    "LightingStyle": ("Realistic", "Soft"), "SizingMode": ("FixedSize", "PixelsPerStud"),
    "ScaleType": SCALE, "ActuatorType": ACTUATORS, "AngularActuatorType": ACTUATORS,
    "Shape": ("Box", "Sphere", "Cylinder", "Disc"),
    "DragDetector.DragStyle": ("TranslateLine", "TranslatePlane", "TranslatePlaneOrLine",
        "TranslateLineOrPlane", "TranslateViewPlane", "RotateAxis", "RotateTrackball", "Scriptable", "BestForDevice"),
    "UIDragDetector.DragStyle": ("TranslatePlane", "TranslateLine", "Rotate", "Scriptable"),
}
START = "local function StudioFilters(): ()\n"
END = "end\nStudioFilters()\n"
IDENT = re.compile(r"[a-zA-Z_][a-zA-Z0-9_]*\Z")


def indexed_names(filters):
    text = filters.text
    pairs = re.compile(rb"\x48\x8d\x15(.{4})\x0f\x10.\x24.\x48\x8d\x0d(.{4})\x0f\x29", re.S)
    for hit in pairs.finditer(text):
        offset = filters.code + hit.end(1) + struct.unpack("<i", hit[1])[0] - filters.pool
        descriptor = filters.code + hit.end(2) + struct.unpack("<i", hit[2])[0]
        if 0 <= offset < len(filters.strings) and descriptor > filters.base + len(filters.data):
            name = filters.strings[offset:offset+96].split(b"\0")[0]
            if re.fullmatch(rb"[A-Za-z_]\w*", name):
                filters.names.setdefault(descriptor, name.decode())


@dataclass(frozen=True)
class Step:
    op: str
    label: str = ""
    target: int = -1
    value: int | None = None
    width: int = 0
    global_key: int = 0
    operand: str = ""


def steps(filters, address):
    start = address - filters.code
    if not 0 <= start < len(filters.text):
        return {}
    code = []
    stop = address
    for ins in filters.decoder.disasm(filters.text[start:start + 4096], address):
        op = ins.mnemonic
        if op == "int3":
            break
        args = ins.operands
        value = args[-1].imm if args and args[-1].type == X86_OP_IMM else None
        target = -1
        if (op.startswith("j") or op == "call") and value is not None:
            target = value
            if op.startswith("j") and address <= target < address + 4096:
                stop = max(stop, target)
        key, label, width = 0, "", 0
        for arg in args:
            if arg.type == X86_OP_MEM and arg.mem.base == X86_REG_RIP:
                key = ins.address + ins.size + ins.disp
                label = filters.label(key) or ""
                if key != 0 and not label and op in ("ucomiss", "comiss"):
                    pos = key - filters.pool
                    if 0 <= pos <= len(filters.strings)-4:
                        value = struct.unpack_from("<f", filters.strings, pos)[0]
            elif arg.type == X86_OP_MEM:
                width = arg.size
        code.append((ins.address, Step(op, label, target, value, width, key, ins.op_str)))
        if ins.address >= stop and (op == "ret" or (op == "jmp" and not address <= target < address + 4096)):
            break
    return dict(code)


def jump(code, target):
    return next((i for i, address in enumerate(code) if address == target), -1)


def dispatch(code):
    items = list(code.values())
    for i, ins in enumerate(items):
        if ins.op != "cmp" or not ins.label:
            continue
        j = i + 1
        while j < len(items) and items[j].op in ("mov", "movzx", "lea"):
            j += 1
        if j < len(items) and items[j].op == "jmp":
            j = jump(code, items[j].target)
        if 0 <= j < len(items):
            if items[j].op == "je":
                yield ins.label, jump(code, items[j].target)
            elif items[j].op == "jne":
                yield ins.label, j + 1


def constant(items, pos):
    if not 0 <= pos < len(items):
        return None
    for s in items[pos:pos+10]:
        if s.op in ("add", "pop", "nop") or "rsp" in s.operand:
            continue
        if s.op == "mov" and s.operand == "al, 1":
            return True
        if s.op == "xor" and s.operand in ("al, al", "eax, eax"):
            return False
        return None


def comparison(code, pos):
    items = list(code.values())
    if not 0 <= pos < len(items):
        return None
    for j in range(pos, min(pos+9, len(items)-1)):
        current, branch = items[j:j+2]
        if current.op in ("mov", "movzx", "lea", "call", "nop", "add"):
            continue
        if current.label or current.global_key or current.op not in ("cmp", "test"):
            return None
        if current.op == "test":
            args = current.operand.split(", ")
            if len(args) != 2 or args[0] != args[1]:
                return None
            value = 0
        else:
            value = current.value
            if value is None and current.operand.endswith(", al") and current.width == 1:
                value = 0
        if value is None:
            return None
        if branch.op in ("sete", "setne"):
            return branch.op == "setne", value
        if branch.op in ("je", "jne") and constant(items, jump(code, branch.target)) is True:
            return branch.op == "jne", value
        if branch.op in ("je", "jne") and constant(items, j+2) is True:
            return branch.op == "je", value
        return None


def expression(kind, key, test):
    equal, value = test
    names = DOMAINS.get(kind + "." + key, DOMAINS.get(key))
    if names is None:
        if value not in (0, 1):
            return
        return "true" if bool(value) == equal else "false"
    if 0 <= value < len(names):
        quoted = json.dumps(names[value])
        return quoted if equal else f"Except({quoted})"


def category_tests(code, kind):
    categories = CATEGORY_KEYS.get(kind, {})
    found = {}
    name = b""
    items = list(code.values())
    for i, s in enumerate(items):
        if s.op not in ("cmp", "movabs") or s.value is None or s.value < 0:
            continue
        if s.op != "movabs" and not s.width:
            continue
        size = 8 if s.op == "movabs" else s.width
        if s.value >= 1 << (size * 8):
            continue
        value = s.value.to_bytes(size, "little")
        if not value.isalpha():
            continue
        name = value if value[:1].isupper() else name + value
        group = name.decode()
        if group not in categories or i+1 >= len(items) or items[i+1].op != "jne":
            continue
        test = comparison(code, i+2)
        key = categories[group]
        if not test:
            continue
        result = expression(kind, key, test)
        if not result:
            continue
        keys = {key: result}
        if group == "TwistLimits":
            prior = comparison(code, i+4)
            if not prior or expression(kind, "LimitsEnabled", prior) != "true":
                continue
            keys["LimitsEnabled"] = "true"
        found[group] = keys
    if kind == "RopeConstraint" and name == b"Winch":
        for i, s in enumerate(items[:-1]):
            if s.op == "cmp" and s.width == 1 and s.operand.endswith(", al") and items[i+1].op == "jne":
                found["Winch"] = {"WinchEnabled": "true"}
    return found

def display_flags(filters, used, settings):
    pool = filters.strings
    upper = re.escape(struct.pack("<I", filters.image >> 32))
    entries = re.compile(rb"(.{4}" + upper + rb")(.{1}\0{7})(.{4}" + upper + rb")", re.S)
    flags = {}
    for match in entries.finditer(pool):
        offset, length, target = struct.unpack("<QQQ", match[0])
        target -= filters.image
        if target not in used:
            continue
        pos = offset - filters.image - filters.pool
        if not 0 <= pos <= len(pool)-length-1 or not 4 <= length <= 200:
            continue
        name = pool[pos:pos+length]
        if not re.fullmatch(rb"[A-Za-z_]\w+", name):
            continue
        name = name.decode()
        options = {str(settings.get(prefix + name, "")).lower() for prefix in ("FFlag", "DFFlag", "SFFlag")}
        options &= {"true", "false"}
        flags[target] = (name, next(iter(options)) == "true" if len(options) == 1 else None)
    return flags

def resolve(code, field, flags, base):
    items = list(code.values())
    addresses = {address: i for i, address in enumerate(code)}
    pos, result, equal = 0, None, None
    for _ in range(len(items)):
        if pos >= len(items):
            return "review"
        s = items[pos]
        pos += 1
        if s.op == "ret":
            return "hide" if result is True else "show" if result is False else "review"
        if s.op in ("je", "jne", "jmp"):
            if s.op != "jmp":
                if equal is None:
                    return "review"
                if equal != (s.op == "je"):
                    continue
            if s.target not in addresses:
                return "base" if s.target in base else "review"
            pos = addresses[s.target]
        elif s.op == "cmp":
            if s.label:
                equal = field == s.label
            elif s.global_key in flags and s.value in (0, 1):
                value = flags[s.global_key][1]
                equal = None if value is None else value == s.value
            else:
                equal = None
        elif s.op == "test" and s.operand == "al, al":
            equal = None if result is None else not result
        elif s.op in ("sete", "setne") and s.operand == "al":
            result = None if equal is None else equal == (s.op == "sete")
        elif s.op == "mov" and s.operand in ("al, 1", "al, 0"):
            result = s.value == 1
        elif s.op == "movzx" and s.global_key in flags and s.operand.startswith("eax,"):
            result = flags[s.global_key][1]
        elif s.op == "xor" and s.operand in ("al, al", "eax, eax"):
            result, equal = False, True
        elif s.op in ("nop", "push", "pop", "endbr64") or "rsp" in s.operand:
            continue
        elif s.op in ("mov", "lea", "movzx"):
            if s.operand.split(",")[0] in ("rax", "eax", "al"):
                result = None
        else:
            return "review"
    return "review"


def direct_conditions(code, kind):
    result = {}
    items = list(code.values())
    pairs = list(dispatch(code))
    for label, pos in pairs:
        key = BINDINGS.get(kind, {}).get(label)
        if not key or pos < 0:
            continue
        test = comparison(code, pos)
        value = expression(kind, key, test) if test else None
        if value:
            result[label] = {key: value}
    if kind in ("AirController", "ClimbController", "GroundController", "AngularVelocity", "VectorForce"):
        for i, ins in enumerate(items[:-1]):
            if ins.op != "cmp" or ins.global_key or ins.value is None or ins.width not in (1, 4):
                continue
            branch = items[i+1]
            if branch.op not in ("je", "jne"):
                continue
            end = jump(code, branch.target)
            if end <= i+2:
                continue
            labels = {step.label for step in items[i+2:end] if step.label}
            for label in labels:
                if ins.width == 1 and label in ("BalanceSpeed", "BalanceMaxTorque") and ins.value == 0:
                    result[label] = {"BalanceRigidityEnabled": "false" if branch.op == "je" else "true"}
                if ins.width == 4 and label in ("Attachment1", "ReactionTorqueEnabled") and ins.value < len(RELATIVE):
                    if branch.op == "je" and 0 <= ins.value:
                        result[label] = {"RelativeTo": json.dumps(RELATIVE[ins.value])}
    if kind in ("Beam", "ParticleEmitter", "Trail", "SurfaceGui", "BillboardGui"):
        for label, pos in pairs:
            if label != "Brightness" or pos < 0:
                continue
            for j in range(pos, min(pos+30, len(items)-2)):
                s = items[j]
                if s.label or s.op == "ret":
                    break
                if s.op == "ucomiss" and s.value == 1 and items[j+1].op == "jp":
                    result[label] = {"LightInfluence": "Except(1)"}
                    if kind in ("SurfaceGui", "BillboardGui"):
                        result[label]["AlwaysOnTop"] = "false"
                    break
    if kind in ("Camera", "ViewportCamera"):
        checks = [(i, s) for i, s in enumerate(items) if s.op == "cmp" and s.width == 4 and s.value == 1]
        if len(checks) == 1:
            idx, _ = checks[0]
            split = jump(code, items[idx+1].target)
            if items[idx+1].op == "jne" and split > idx:
                for pos, ins in enumerate(items):
                    if ins.label in ("FieldOfView", "DiagonalFieldOfView", "MaxAxisFieldOfView", "FieldOfViewMode",
                                     "OrthographicMode", "OrthographicSize"):
                        result[ins.label] = {"ProjectionType": 'Except("Orthographic")' if pos < split else '"Orthographic"'}
    if kind == "ControllerPartSensor":
        if any(s.op == "test" and s.value == 0xfffffffd for s in items):
            for label, pos in pairs:
                if label in ("LadderSearchOffset", "LadderSearchHeight") and pos >= 0:
                    result[label] = {"SensorMode": 'OneOf("Ladder", "ClassicLadder")'}
    if kind == "AudioEmitter":
        for label, pos in pairs:
            if label in ("DistanceAttenuationBounds", "DistanceAttenuation"):
                test = comparison(code, pos)
                if test and test[1] == 0:
                    result[label] = {"DistanceAttenuationMode": '"Custom"' if test[0] else 'Except("Custom")'}
    if kind in ("AudioEmitter", "AudioListener"):
        for label, pos in pairs:
            if label == "PositionInstance" and pos >= 0 and any(
                    s.op == "cmp" and s.value == 1 and s.width == 4 for s in items[pos:pos+4]):
                result[label] = {"PositionType": '"Instance"'}
    if kind in ("ParticleEmitter", "ParticleEmitter2D"):
        for label, pos in pairs:
            if pos < 0 or not label.startswith(("Warp", "Detail", "BaseWarp")) or label.endswith("Enabled"):
                continue
            body = items[pos:pos+10]
            if not any(s.op == "cmp" and s.global_key for s in body):
                continue
            if label == "DetailWarpStrength":
                if sum(s.op == "cmp" and s.width == 1 for s in body) >= 2:
                    result[label] = {"DetailEnabled": "true", "WarpEnabled": "true"}
            elif label.startswith("Detail"):
                result[label] = {"DetailEnabled": "true"}
            else:
                result[label] = {"WarpEnabled": "true"}
    if kind == "Model":
        for label, pos in pairs:
            if label == "WorldPivot" and constant(items, pos):
                result[label] = {"PrimaryPart": "Unset"}
    if kind == "Lighting":
        for label, pos in pairs:
            if label in ("FogStart", "FogEnd", "FogColor") and pos >= 0 and items[pos].width == 8:
                result[label] = {}
    if kind == "Workspace":
        labels = {key for key, pos in pairs if constant(items, pos)}
        if {"StreamingMinRadius", "StreamingTargetRadius"} <= labels:
            for field in ("StreamingMinRadius", "StreamingTargetRadius", "StreamingIntegrityMode",
                          "ModelStreamingBehavior", "StreamingAdaptiveRadius", "EnableSLIMAvatars", "StreamOutBehavior"):
                if any(step.label == field for step in items):
                    result[field] = {"StreamingEnabled": "true"}
                    if field in ("StreamingTargetRadius", "StreamOutBehavior"):
                        result[field]["StreamingAdaptiveRadius"] = "false"
    if kind == "FollowTwistBoneBehavior":
        fields = {f for f, _ in pairs}
        if {"StartBone", "EndBone", "Axis"} <= fields and sum(
                s.op == "cmp" and s.operand == "eax, 2" for s in items) == 2:
            result["Axis"] = {"AxisMode": 'Except("StartToEndBone")'}
            for field in ("StartBone", "EndBone"):
                result[field] = {"AxisMode": '"StartToEndBone"'}
    if kind == "AudioFilter":
        for label, pos in pairs:
            if pos < 0:
                continue
            body = items[pos:pos+10]
            if label == "Q" and any(s.op == "cmp" and s.value == 11 for s in body) and any(
                    s.op == "dec" and s.operand == "eax" for s in body) and any(
                    s.op == "cmp" and s.value == 1 for s in body):
                result[label] = {"FilterType": 'Except("LowShelf", "HighShelf", "Lowpass6dB")'}
            if label == "Gain" and any(s.op == "add" and s.value == -3 for s in body) and any(
                    s.op == "cmp" and s.value == 8 for s in body) and any(s.op == "setbe" for s in body):
                result[label] = {"FilterType": 'OneOf("Peak", "LowShelf", "HighShelf")'}
    if kind == "UIShadow":
        for label, pos in pairs:
            if pos < 0 or label not in ("ShowBehindParent", "Spread", "Inset"):
                continue
            if any(s.op == "cmp" and s.operand == "eax, 1" for s in items[pos:pos+12]):
                result[label] = {"Mode": '"Shape"'}
                if label == "ShowBehindParent":
                    result[label]["Inset"] = "false"
    if kind == "BasePart":
        for label, pos in pairs:
            if label == "CanQuery" and constant(items, pos) and any(
                s.op == "test" and s.operand == "al, al" for s in items[-14:]):
                result[label] = {"CanCollide": "false"}
    if kind in ("AlignOrientation", "AlignPosition", "LinearVelocity", "Torque"):
        fields = {field for field, _ in pairs}
        if kind == "Torque" and any(s.value == int.from_bytes(b"Attachme", "little") for s in items):
            fields.add("Attachment1")
        if "Attachment1" in fields:
            result["Attachment1"] = ({"Mode": '"TwoAttachment"'} if kind.startswith("Align")
                                     else {"RelativeTo": '"Attachment1"'})
        if kind == "LinearVelocity" and "ReactionForceEnabled" in fields:
            result["ReactionForceEnabled"] = {"RelativeTo": '"Attachment1"'}
    if kind == "Sky":
        for label, pos in pairs:
            if label in ("CelestialBodiesShown", "MoonAngularSize", "SunAngularSize", "MoonTextureContent",
                         "SunTextureContent", "StarCount", "SkyboxOrientation") and constant(items, pos):
                result[label] = {"Parent": "OutsideViewport"}
    if kind == "UIStroke":
        for label, pos in pairs:
            if label in ("BorderOffset", "BorderStrokePosition", "ZIndex") and pos >= 0:
                if any(s.op == "sete" for s in items[pos:pos+9]):
                    result[label] = {"Parent": "StrokeParent", "ApplyStrokeMode": '"Border"'}
    return result


def content_name(field):
    if field in CONTENT_NAMES:
        return CONTENT_NAMES[field]
    return re.sub("(Id|ID)$", "", field) + "Content"


def recover(filters, snapshot, settings, source):
    indexed_names(filters)
    slot = filters.locate()
    locations = {kind: filters.method(kind, slot) for kind in snapshot}
    programs = {addr: steps(filters, addr) for addr in set(locations.values())}
    for native in ("ImageLabel", "GuiImageButton"):
        code = programs.get(locations.get(native), {})
        if not code:
            continue
        tail = list(code.values())[-1]
        if tail.op == "jmp" and tail.target not in programs:
            helper = steps(filters, tail.target)
            if helper and {"SliceCenter", "SliceScale", "TileSize"} <= {s.label for s in helper.values()}:
                programs[locations[native]] = {**code, **helper}
    used = {s.global_key for rows in programs.values() for s in rows.values() if s.global_key and not s.label}
    flags = display_flags(filters, used, settings)
    report, lines = {}, set()
    fallbacks = {(k, g): names for k, g, names in re.findall(
        r'WhenCategory\("(\w+)", "([\w ]+)", "([\w ]+)"', source)}
    for native, location in locations.items():
        kind = ALIASES.get(native, native)
        code = programs[location]
        refs = {x.label for x in code.values() if x.label and IDENT.fullmatch(x.label)}
        used_flags = {flags[x.global_key] for x in code.values() if x.global_key in flags}
        conditions = direct_conditions(code, kind)
        groups = category_tests(code, kind)
        hidden, pairs, review, visible = [], {}, [], []
        for field in sorted(refs):
            if field in conditions:
                continue
            outcome = resolve(code, field, flags, programs)
            if outcome == "hide":
                if ("PropertiesWidgetHideContentIds", True) in used_flags and not field.endswith("Content"):
                    disabled = {k: (n, False if n == "PropertiesWidgetHideContentIds" else v) for k, (n, v) in flags.items()}
                    if resolve(code, field, disabled, programs) != "hide":
                        pairs[field] = content_name(field)
                        continue
                if field not in ("Capabilities", "Sandboxed") and kind != "Instance":
                    hidden.append(field)
                    continue
            if outcome in ("base", "show"):
                visible.append(field)
            else:
                review.append(field)
        if kind in ("HumanoidRigDescription", "DigitsRigDescription"):
            if {"Size", "Range"} <= set(snapshot[native]["categories"]) and any(
                    constant(list(code.values()), jump(code, s.target)) for s in code.values() if s.op == "je"):
                for name in ("Size", "Range"):
                    groups[name] = {"test": "hidden"}
                    lines.add(f'OmitGroup("{kind}", "{name}")')
        if kind in ("Decal", "Texture") and ("PropertiesWidgetHideContentIds", True) in used_flags:
            for label, pos in dispatch(code):
                if label in ("NormalMap", "MetalnessMap", "RoughnessMap", "ColorMap", "TextureContent"):
                    if constant(list(code.values()), pos):
                        pairs[label] = "ColorMapContent" if label == "TextureContent" else content_name(label)
                        if label in review:
                            review.remove(label)
            if "TextureContent" in pairs:
                pairs["Texture"] = "ColorMapContent"
        if kind == "BaseScript" and "Disabled" in hidden:
            hidden.remove("Disabled")
            pairs["Disabled"] = "Enabled"
        if kind in ("DragDetector", "UIDragDetector", "BaseWrap", "WrapLayer") and (
                "PropertiesWidgetHideContentIds", True) in used_flags:
            for label, pos in dispatch(code):
                if label in ("CursorIcon", "ActivatedCursorIcon", "CageMeshId", "ReferenceMeshId"):
                    if constant(list(code.values()), pos):
                        pairs[label] = content_name(label)
                        if label in review:
                            review.remove(label)
        if kind == "BasePart" and "Surface" in snapshot[native]["categories"] and any(
                s.op == "cmp" and s.value == 6 for s in code.values()):
            lines.add('SurfaceRows()')
            groups["Surface"] = {"test": "any non-smooth face"}
        for group, tests in groups.items():
            if (kind, group) in fallbacks and group != "Surface":
                lines.add(f'WhenCategory("{kind}", "{group}", "{fallbacks[kind, group]}", {predicate(tests)})')
        by_rule = defaultdict(list)
        for field, tests in conditions.items():
            by_rule[predicate(tests)].append(field)
        for test, fields in by_rule.items():
            if "Attachment1" in fields:
                fields.remove("Attachment1")
                lines.add(f'Attachment("{kind}", {test})')
            if fields:
                suffix = ", nil, nil, true" if "StrokeParent" in test else ""
                if kind == "Lighting" and test == "{  }":
                    suffix = ', nil, "Atmosphere"'
                lines.add(f'When("{kind}", "{" ".join(sorted(fields))}", {test}{suffix})')
        if hidden:
            lines.add(f'Omit("{kind}", "{" ".join(hidden)}")')
        for field, preferred in pairs.items():
            lines.add(f'Prefer("{kind}", "{preferred}", "{field}")')
        targets = {i.target for i in code.values() if i.op in ("call", "jmp")}
        report[native] = {"mappedClass": kind, "conditions": conditions, "categories": groups,
                          "hidden": hidden, "replacements": pairs, "unchanged": visible, "review": review,
                          "flags": dict(sorted(used_flags)),
                          "base": sorted({n for n, addr in locations.items()
                                          if addr in targets})}
    for name in ("Capabilities", "Sandboxed"):
        root = programs[locations["Instance"]]
        if resolve(root, name, flags, programs) != "hide":
            continue
        exceptions = {"BaseScript"}
        for cls, row in report.items():
            if cls != "Instance" and name in row["review"]:
                exceptions.add(row["mappedClass"])
        lines.add(f'DefaultHidden("{name}", "{" ".join(sorted(exceptions))}")')
        report["Instance"]["review"].remove(name)
        report["Instance"].setdefault("defaultHidden", {})[name] = sorted(exceptions)
    for native, row in report.items():
        shared = [key for key in locations if locations[key] == locations[native] and key != native]
        row["sharedWith"] = shared
        derived = "defaultHidden" in row or any(row[k] for k in ("hidden", "conditions", "categories", "replacements"))
        if derived:
            row["status"] = "generated"
        elif any(report[key]["conditions"] or report[key]["categories"] for key in shared):
            row["status"] = "shared"
        elif not row["review"] and (row["unchanged"] or len(programs[locations[native]]) == 1 and row["base"]):
            row["status"] = "no local change detected"
        else:
            row["status"] = "review"
    return sorted(lines), report


def predicate(tests):
    return "{ " + ", ".join(f"{key} = {value}" for key, value in sorted(tests.items())) + " }"

def generate(filters, snapshot, source, settings):
    lines, report = recover(filters, snapshot, settings, source)
    if len(report) < 50 or not lines:
        raise ValueError("No reliable visibility data")
    prefix, block = source.split(START)
    old, suffix = block.split(END)
    old_lines = {line.strip() for line in old.splitlines() if line.strip()}
    required = ('When("Humanoid", "JumpHeight"', 'When("Sound", ', 'When("UIFlexItem", ',
                'WhenCategory("HingeConstraint", "Limits"', 'WhenCategory("HingeConstraint", "Motor"')
    if not all(any(line.startswith(key) for line in lines) for key in required):
        raise ValueError("Studio anchor filters changed. Keeping the previous rules.")
    if old_lines and len(lines) < len(old_lines) * 0.75:
        raise ValueError("Unexpected reduction in generated rules. Keeping the previous rules.")
    def required_outputs(rows):
        for row in rows:
            parts = re.findall(r'"([^"]*)"', row)
            if row.startswith("When("):
                for name in parts[1].split():
                    yield parts[0] + "." + name
            elif row.startswith(("Attachment(", "WhenCategory(")):
                yield row.split("{", 1)[0]

    dropped = set(required_outputs(old_lines)) - set(required_outputs(lines))
    if dropped:
        raise ValueError("Unrecognized visibility changes. Check " + ", ".join(sorted(dropped)))
    if any(not re.fullmatch(r'[A-Za-z0-9_,.() "=}{]+', line) for line in lines):
        raise ValueError("Unexpected generated rule")
    region = "".join("\t" + line + "\n" for line in lines)
    return prefix + START + region + END + suffix, report
