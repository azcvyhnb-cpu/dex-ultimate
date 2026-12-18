import json
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import check_studio_properties as audit
import extract_studio_properties as extractor


def test_decoder():
    step = extractor.Step
    sound = {1: step("cmp", label="PlaybackRegion"), 2: step("je", target=6),
             3: step("cmp", label="LoopRegion"), 4: step("je", target=6),
             5: step("jmp", target=30), 6: step("cmp", width=1, value=0),
             7: step("sete", operand="al"), 8: step("ret")}
    for op, expected in (("sete", "true"), ("setne", "false")):
        sound[7] = step(op, operand="al")
        result = extractor.direct_conditions(sound, "Sound")
        assert result == {name: {"PlaybackRegionsEnabled": expected} for name in ("LoopRegion", "PlaybackRegion")}
    sound[7] = step("call", target=100)
    assert extractor.direct_conditions(sound, "Sound") == {}
    gate = {1: step("cmp", global_key=80, value=0), 2: step("je", target=7),
            3: step("cmp", label="Asset"), 4: step("jne", target=7),
            5: step("mov", operand="al, 1", value=1), 6: step("ret"), 7: step("jmp", target=30)}
    for state, expected in ((True, "hide"), (False, "base"), (None, "review")):
        assert extractor.resolve(gate, "Asset", {80: ("DisplayFlag", state)}, {30}) == expected
    assert extractor.resolve(gate, "Asset", {}, {30}) == "review"
    flex = {1: step("cmp", label="GrowRatio"), 2: step("jne", target=30),
            3: step("cmp", value=4), 4: step("setne", operand="al"), 5: step("ret")}
    assert extractor.direct_conditions(flex, "UIFlexItem")["GrowRatio"]["FlexMode"] == '"Custom"'
    flex[3] = step("cmp", value=300)
    assert not extractor.direct_conditions(flex, "UIFlexItem")
    print("PASS: branch polarity, missing flags, unknown helpers and unsupported enum values")


def run():
    test_decoder()
    first = {"signature": "a", "categories": ["Motor"], "fields": ["Speed"]}
    second = {"signature": "b", "categories": ["Servo"], "fields": ["Torque"]}
    before = {"Same": first, "Changed": first, "Removed": first, "Logic": first}
    after = {"Same": first, "Changed": second, "Added": second, "Logic": dict(first, signature="c")}
    delta = audit.changes(before, after)
    assert "Same" not in delta
    assert delta["Changed"]["fields"] == {"added": ["Torque"], "removed": ["Speed"]}
    assert delta["Changed"]["categories"] == {"added": ["Servo"], "removed": ["Motor"]}
    assert delta["Added"]["filter"] == "added" and delta["Removed"]["filter"] == "removed"
    assert delta["Logic"] == {"filter": "changed"}
    assert audit.changes(before, before) == {}

    with TemporaryDirectory() as temp:
        baseline = Path(temp) / "baseline.json"
        report = Path(temp) / "report.json"
        with patch.multiple(audit, BASELINE=baseline, REPORT=report):
            initial = audit.check()
            if initial is None:
                return
            assert not initial["unconfirmedGroups"]
            assert initial["coverage"]["Sound"]["conditions"]["LoopRegion"] == {"PlaybackRegionsEnabled": "true"}
            assert initial["coverage"]["HingeConstraint"]["categories"]["Servo"] == {"ActuatorType": '"Servo"'}
            if initial["settingsAvailable"]:
                assert not initial["generatedChanges"], "checked-in filters need regeneration"
            saved = json.loads(baseline.read_text())
            assert {"PlaybackRegion", "LoopRegion"} <= set(saved["filters"]["Sound"]["fields"])
            assert initial["coverage"].keys() == saved["filters"].keys()
            repeated = audit.check()
            assert not repeated["changes"]
            assert repeated["coverage"] == initial["coverage"]
            saved["filters"]["Sound"]["fields"].append("RemovedField")
            baseline.write_text(json.dumps(saved))
            diff = audit.check()["changes"]
            assert list(diff) == ["Sound"]
            assert diff["Sound"]["fields"]["removed"] == ["RemovedField"]
            assert json.loads(baseline.read_text()) == saved
            invalid = Path(temp) / "RobloxStudioBeta.exe"
            invalid.write_bytes(bytes(256))
            try:
                audit.check(invalid, accept=True)
            except ValueError:
                pass
            else:
                raise AssertionError("Accepted an invalid Studio image")
            assert json.loads(baseline.read_text()) == saved
    print("PASS: Studio filter discovery, stable scans, field and category changes, baseline retention")


if __name__ == "__main__":
    run()
