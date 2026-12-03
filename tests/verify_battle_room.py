"""Run authored encounters through each room mode and compare their publications."""
import argparse
import json
import os
from pathlib import Path
import subprocess


ROOT = Path(__file__).resolve().parents[1]
MODES = ("normal", "skip", "without_observer_window")
ENCOUNTERS = {
    "warlk-turns": [
        "--stage=explore", "--member=罗恩", "--preferred-slot=skill_1", "--initial-energy=40",
        "--encounter=res://10_Content/Battle/Encounters/regular.tres",
    ],
    "health-loss": [
        "--stage=explore", "--member=塞琳", "--preferred-slot=skill_2", "--initial-energy=40",
        "--actor-order=a:medic,a:duelist",
        "--encounter=res://tests/fixtures/ultimate_counter/encounter.tres",
    ],
    "composition": ["--stage=composition"],
    "medic-regular": [
        "--stage=explore", "--member=米菈", "--preferred-slot=skill_2", "--initial-energy=40",
        "--encounter=res://10_Content/Battle/Encounters/regular.tres",
    ],
}

ENCOUNTERS["health-retry"] = [*ENCOUNTERS["health-loss"], "--verify-counter-rollback"]


def read_trace(path):
    return json.loads(path.read_text(encoding="utf-8"))


def normalized_steps(trace):
    steps = trace["steps"]
    # An entry gets a fresh table ID per process. All child IDs retain their suffixes.
    table_id = steps[0]["intent"]["table_id"]
    return [json.dumps(step, ensure_ascii=False, sort_keys=True).replace(table_id, "<table>")
            for step in steps]


def compare(reference, sample, mode):
    if reference["configuration"] != sample["configuration"]:
        raise ValueError(f"{mode}: loaded content differs")
    expected, actual = normalized_steps(reference), normalized_steps(sample)
    if len(actual) != len(expected):
        raise ValueError(f"{mode}: expected {len(expected)} commands, got {len(actual)}")
    for index, (left, right) in enumerate(zip(expected, actual), 1):
        if left != right:
            raise ValueError(f"{mode}: different command or publication at step {index}")


def settlement_items(trace):
    # Room observations vary with the playback mode. The underlying items reference
    # the same command, original trace row and locally numbered fact in every run.
    table_id = trace["steps"][0]["intent"]["table_id"]
    items = [{key: value for key, value in item.items() if key != "room_indices"}
             for item in trace["items"] if item["step_index"] >= 0]
    for index, step in enumerate(trace["steps"]):
        rows = [row for item in items if item["step_index"] == index for row in item["rows"]]
        raw = step["result"]["trace"]
        if [row["trace_index"] for row in rows] != list(range(len(raw))):
            raise ValueError(f"Missing or reordered trace at command {index + 1}")
        for row, record in zip(rows, raw):
            if row["kind"] != record["kind"] or row["sequence"] != record["sequence"]:
                raise ValueError(f"Invalid source reference at command {index + 1}")
    return json.dumps([items, trace["request_paths"]], sort_keys=True).replace(table_id, "<table>")


def counter_evidence(room, skill, threshold):
    steps = room["steps"]
    commits = [s["result"] for s in steps if s["result"]["status"] == "committed"]
    facts = [f for result in commits for f in result["facts"]]
    rows = [r for result in commits for r in result["trace"]]
    changes = [f for f in facts if f["kind"] == "ultimate_counter_changed" and f["skill"] == skill]
    casts = [f for f in facts if f["kind"] == "action_started" and f.get("skill") == skill]
    resets = [f for f in changes if f["before"] == 0]
    assert casts and len(casts) == len(resets), "Each committed cast resets exactly once"
    assert commits[0]["state"]["units"]["e:boss"]["ultimate_counter"]["remaining"] == threshold
    evidence = []
    for cast, reset in zip(casts, resets):
        request = cast["request_id"]
        action = cast["action_id"]
        source = reset["source_fact"]
        origin = next(f for f in facts if (f["attempt_id"], f["fact_sequence"]) ==
                      (source["attempt_id"], source["fact_sequence"]))
        expected_kind = "turn_finished" if threshold == 3 else "health_lost"
        assert origin["kind"] == expected_kind
        if threshold == 3:
            assert origin["actor"] == "e:boss" and origin["turn_kind"] == "regular"
        else:
            assert origin["recipient"] == "e:boss" and origin["actual_damage"] > 0
        ready, = [f for f in changes if f["remaining"] == 0 and f["source_fact"] == source]
        handoffs = [r for r in rows if r.get("request_id") == request]
        check, = [r for r in handoffs if r["kind"] == "ultimate_checked"]
        enter, = [r for r in handoffs if r["kind"] == "ultimate_inserted"]
        resume, = [r for r in handoffs if r["kind"] == "ultimate_resumed"]
        assert check["details"]["accepted"] and enter["details"]["request"]["counter_source"] == source
        pay, = [r["details"] for r in rows if r["kind"] == "action_started" and r["action_id"] == action]
        assert pay["cost"]["energy"] == pay["cost"]["charge"] == 0
        action_rows = [r for r in rows if r["action_id"] == action]
        assert not any(r["kind"] == "enemy_budget_spent" for r in action_rows)
        visits = [r["details"] for r in action_rows if r["kind"] == "effect_target"
                  and r.get("operation_source", {}).get("skill_id") == skill]
        inputs = [r["details"] for r in action_rows if r["kind"] == "damage_inputs_prepared"]
        assert visits and all(v["segment"] == 1 and v["distribution"] == "GROUP" for v in visits)
        assert inputs and all((v["power_percent"], v["pose_damage"]) == (108, 18) for v in inputs)
        assert reset["successful_action_id"] == action and reset["request_id"] == request
        assert reset["remaining"] == threshold and cast["turn_kind"] == "inserted"
        assert resume["details"]["inserted_turn_id"] == enter["turn_id"] == cast["turn_id"]
        assert resume["details"]["resume_turn_id"] == enter["details"]["resume_turn_id"] != cast["turn_id"]
        ends = [f for f in facts if f["kind"] == "action_finished" and f["turn_id"] == cast["turn_id"]]
        assert ends and all(f["fact_sequence"] < reset["fact_sequence"] for f in ends)
        if threshold == 3:
            assert [f["remaining"] for f in changes[:4]] == [2, 1, 0, 3]
            turns = [f["turn_id"] for f in facts[:facts.index(ready)] if f["kind"] == "turn_finished"
                     and f["turn_kind"] == "regular" and f["actor"] == "e:boss"]
            if not evidence:
                assert len(turns) == len(set(turns)) == 3 and turns[-1] == origin["turn_id"]
        evidence.append({"source_fact": source, "source_turn": origin["turn_id"],
                         "ready": [ready["step"], ready["fact_sequence"]],
                         "admitted_trace": [check["step"], check["sequence"]], "request": request,
                         "cast": [cast["step"], cast["fact_sequence"]], "action": action,
                         "inserted_turn": cast["turn_id"], "targets": [v["requested_target"] for v in visits],
                         "reset": [reset["step"], reset["fact_sequence"], reset["remaining"]],
                         "resumed_trace": [resume["step"], resume["sequence"]],
                         "parent_turn": resume["details"]["resume_turn_id"]})
    if threshold == 2:
        ready = next(f for f in changes if f["remaining"] == 0 and f["action_id"])
        siblings = [f for f in facts if f["action_id"] == ready["action_id"]]
        last_loss = [f for f in siblings if f["kind"] == "health_lost"][-1]
        assert ready["fact_sequence"] < last_loss["fact_sequence"] < siblings[-1]["fact_sequence"]
        assert siblings[-1]["kind"] == "action_finished"
        evidence[0]["remaining_hit"] = [last_loss["step"], last_loss["fact_sequence"]]
    return evidence


def healing_evidence(room):
    steps = room["steps"]
    idx, = [i for i, s in enumerate(steps) if s["intent"].get("skill") == "group_restore"]
    booked = steps[idx]["result"]
    holder = "a:warden"
    assert booked["kind"] == "reservation" and steps[idx-1]["result"]["state"]["units"][holder]["charge"] == 100
    assert booked["state"]["units"][holder]["charge"] == 100
    request, = [r["request_id"] for r in booked["trace"] if r["kind"] == "ultimate_reserved"]
    cast, = [s["result"] for s in steps if any(f["kind"] == "action_started" and f["request_id"] == request
                                               for f in s["result"]["facts"])]
    payment, = [r["details"] for r in cast["trace"] if r["kind"] == "action_started" and r["request_id"] == request]
    assert (payment["before"]["charge"], payment["cost"]["charge"], payment["after"]["charge"]) == (100, 100, 0)
    visits = [r["details"] for r in cast["trace"] if r["kind"] == "effect_target" and r["request_id"] == request]
    primary = steps[idx]["intent"]["selected_target"]
    targets = [primary] + [a for a in booked["state"]["allies"] if a != primary and booked["state"]["units"][a]["hp"] > 0]
    assert [(v["segment"], v["requested_target"]) for v in visits] == [(n, a) for n in (1, 2) for a in targets]
    return {"request": request, "booked_step": booked["state"]["step"], "booked_charge": 100,
            "cast_step": cast["state"]["step"], "paid": 100, "remaining": 0, "targets_per_wave": targets}


def verify_encounter(godot, directory, arguments):
    directory.mkdir()
    reference = None
    world_return = None
    for mode in MODES:
        room_path = directory / f"{mode}.json"
        direct_path = directory / "direct.json"
        environment = os.environ.copy()
        environment["MAGICAL_BATTLE_TRACE"] = str(room_path)
        environment["MAGICAL_DIRECT_TRACE"] = str(direct_path) if mode == "normal" else ""
        command = [str(godot), "--headless", "--path", str(ROOT), "--log-file",
                   str(directory / f"{mode}.log"), "--script", "res://tests/battle_room_smoke.gd",
                   "--", *arguments, f"--mode={mode}", f"--save-dir={directory / (mode + '.save')}"]
        subprocess.run(command, env=environment, check=True, timeout=120)
        if reference is None:
            reference = read_trace(direct_path)
        room = read_trace(room_path)
        compare(reference, room, mode)
        if settlement_items(reference) != settlement_items(room):
            raise ValueError(f"{mode}: settlement transcript differs")
        returns = [record for record in room["room_records"] if record.get("point") == "world_return"]
        if len(returns) != 1 or (world_return is not None and returns[0] != world_return):
            raise ValueError(f"{mode}: inconsistent terminal delivery")
        world_return = returns[0]
    evidence = {"four_paths_equal": True, "winner": world_return["winner"], "commands": len(reference["steps"])}
    normal = read_trace(directory / "normal.json")
    if directory.name == "warlk-turns":
        evidence["casts"] = counter_evidence(normal, "boss_ultimate", 3)
        evidence["rohn"] = healing_evidence(normal)
    elif directory.name.startswith("health-"):
        evidence["casts"] = counter_evidence(normal, "health_ultimate", 2)
        if directory.name == "health-retry":
            attempts = normal["steps"]
            i, = [i for i, s in enumerate(attempts) if s["result"]["status"] == "rolled_back"]
            failed, retried = attempts[i:i+2]
            assert failed["intent"]["playback_id"] == retried["intent"]["playback_id"]
            assert not failed["result"].get("facts") and retried["result"]["status"] == "committed"
            chain = [f for f in retried["result"]["facts"] if f["kind"] == "action_finished"]
            assert [f["skill"] for f in chain] == ["health_ultimate", "retry_follow_up"]
            assert chain[-1]["fact_sequence"] < evidence["casts"][0]["reset"][1]
            evidence["retry"] = {"receipt": failed["intent"]["playback_id"],
                                 "failed_attempt": failed["result"]["attempt_id"],
                                 "committed_attempt": retried["result"]["attempt_id"]}
    facts = sum(len(step["result"].get("facts", [])) for step in reference["steps"])
    evidence["facts"] = facts
    (directory / "evidence.json").write_text(json.dumps(evidence, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"{directory.name}: {len(reference['steps'])} commands, {facts} facts, "
          f"four paths equal, winner={world_return['winner']}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True, help="New directory for traces and isolated saves")
    args = parser.parse_args()
    godot = args.godot.resolve(strict=True)
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=False)
    for name, arguments in ENCOUNTERS.items():
        verify_encounter(godot, output / name, arguments)


if __name__ == "__main__":
    main()
