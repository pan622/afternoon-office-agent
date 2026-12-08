import json
from pathlib import Path


def test_game_content_contract():
    path = Path(__file__).resolve().parents[2] / "game" / "data" / "content.json"
    content = json.loads(path.read_text(encoding="utf-8"))
    assert {gift["rarity"] for gift in content["gifts"]} == {"red", "gold", "purple", "white"}
    assert {gift["rarity"]: gift["affinity"] for gift in content["gifts"]} == {"white": 2, "purple": 4, "gold": 6, "red": 8}
    for chest in content["chests"]:
        assert sum(chest["weights"].values()) == 100
    chests = {chest["id"]: chest for chest in content["chests"]}
    assert chests["silver"]["weights"] == {"red": 0, "gold": 8, "purple": 25, "white": 67}
    assert chests["legend"]["weights"] == {"red": 20, "gold": 50, "purple": 30, "white": 0}
    assert [cg["threshold"] for cg in content["cgs"]] == [20, 40, 60, 80, 100]
    ids = [item["id"] for item in content["collections"]]
    assert len(ids) == len(set(ids))
    assert len([item for item in content["collections"] if item["id"].startswith("photo_")]) == 5
    assert len([item for item in content["collections"] if item["id"].startswith("shelf_")]) == 3
    assert len([item for item in content["collections"] if item["id"].startswith("book_dwarf")]) == 3
    assert len([item for item in content["collections"] if item["id"].startswith("book_cannibal")]) == 3


def test_personal_content_template_is_valid_json():
    path = Path(__file__).resolve().parents[2] / "content" / "templates" / "personal_content.example.json"
    template = json.loads(path.read_text(encoding="utf-8"))
    assert template["owner"]["hard_rules"][0]["contains"] == "爱你"
    assert all("description" in item for item in template["items"].values())
