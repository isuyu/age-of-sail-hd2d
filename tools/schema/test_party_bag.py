"""FB4B：原版记录长度与现代存档的变长随身物契约。"""

import json
from pathlib import Path

from jsonschema import Draft202012Validator

from tools.schema.generate import schemas
from tools.schema.model_contract import MODELS


def test_party_item_slots() -> None:
    assert MODELS["PartyState"]["fields"]["item_ids"]["count"] == 20
    definitions = schemas()["initial_state"]["$defs"]
    spec = definitions["PartyState"]["properties"]["item_ids"]
    validator = Draft202012Validator(spec)
    for size in (19, 20, 21, 199, 200, 201):
        assert validator.is_valid([-1] * size) == (20 <= size <= 200)
    assert not validator.is_valid([-1] * 199 + [-2])
    for path in Path(__file__).parent.glob("*.schema.json"):
        defs = json.loads(path.read_text(encoding="utf-8")).get("$defs", {})
        if "PartyState" in defs:
            assert defs["PartyState"]["properties"]["item_ids"] == spec, path
