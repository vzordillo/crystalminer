#!/usr/bin/env python3
"""Reference offline analyzer for crystalminer assessment CSV exports.

Reproduces the canonical pairing, baseline-reconstruction, exclusion, and
scoring rules of ``mods/crystalminer/assess.lua`` using only the Python 3
standard library (``argparse``, ``csv``, ``json``, ``math``, ``pathlib``,
``sys``).

Key methodological rules:
1. Formula-prefix unescaping: ``assess.lua`` (``A.csv_field``) prepends a
   leading apostrophe (``'``) to non-numeric string fields whose first
   character is ``=``, ``+``, ``-``, ``@``, ``\\t``, or ``\\r`` before RFC 4180
   quoting so spreadsheet software does not evaluate cell text as formulas.
   When decoding string columns (such as ``participant``, ``item``, ``tag``,
   ``region``, and ``discovery``), that synthetic leading ``'`` is stripped
   if and only if immediately followed by one of those six characters.
2. Scope separation and ``intro`` baseline reconstruction (F01/F02):
   - ``full`` (11 items): requires all 11 items in ``phase == "pre"`` for a
     complete baseline and all 11 items in ``phase == "post"`` for a complete
     post-test.
   - ``intro`` (5 items in ``INTRO_IDS``): requires all 5 ``INTRO_IDS`` in
     ``phase == "post_intro"`` for a complete post-test. For the baseline:
     (a) if all 5 ``INTRO_IDS`` are present in ``phase == "pre_intro"``, use
         ``pre_intro``;
     (b) else if ``post_intro`` is complete AND the participant completed all
         11 items of the full ``phase == "pre"`` pre-test, reconstruct the
         5-item introductory baseline from their ``phase == "pre"`` responses
         on ``INTRO_IDS`` (incomplete full pre-tests with 1..10 items do not
         qualify and are reported under ``excluded``);
     (c) otherwise the participant has no introductory baseline.
3. Formative granularity (Audit section 4): on the 5-item ``intro`` scope each
   item corresponds to 20 percentage points. Raw scores, paired counts,
   item-level response frequencies, excluded/incomplete observations, and
   in-world prediction accuracy are reported as primary pilot outputs; Hake
   (1998) ``<g>`` and Marx & Cummings (2007) ``c`` are reported as
   supplementary descriptive metrics.
"""

import argparse
import csv
import json
import math
from pathlib import Path
import sys


ITEMS = (
    {
        "id": "order4",
        "tag": "group order",
        "options": ("1", "2", "4", "8", "I don't know yet"),
        "answer": 2,
    },
    {
        "id": "order6",
        "tag": "group order (transfer)",
        "options": ("2", "3", "6", "12", "I don't know yet"),
        "answer": 2,
    },
    {
        "id": "on_element",
        "tag": "site on a symmetry element",
        "options": ("1", "2", "I don't know yet"),
        "answer": 0,
    },
    {
        "id": "handedness",
        "tag": "handedness",
        "options": (
            "Turning it (a rotation)",
            "Sliding it (a translation)",
            "Mirroring it (a reflection)",
            "None of these",
            "I don't know yet",
        ),
        "answer": 2,
    },
    {
        "id": "inversion",
        "tag": "inversion",
        "options": (
            "2 west and 3 up",
            "2 west and 3 down",
            "2 east and 3 down",
            "I don't know yet",
        ),
        "answer": 1,
    },
    {
        "id": "combine_mm",
        "tag": "combining operations",
        "options": (
            "A half turn about the line where the mirrors meet",
            "A quarter turn about that line",
            "A trip through a centre point (an inversion)",
            "Nothing else",
            "I don't know yet",
        ),
        "answer": 0,
    },
    {
        "id": "rotoinversion",
        "tag": "rotoinversion",
        "options": ("Yes", "No", "I don't know yet"),
        "answer": 1,
    },
    {
        "id": "restriction",
        "tag": "crystallographic restriction",
        "options": ("Yes", "No", "Only cubic crystals", "I don't know yet"),
        "answer": 1,
    },
    {
        "id": "screw",
        "tag": "screw axis",
        "options": (
            "Turns it half a turn",
            "Turns it half a turn and moves it half a repeat along the axis",
            "Mirrors it and moves it half a repeat",
            "I don't know yet",
        ),
        "answer": 1,
    },
    {
        "id": "glide",
        "tag": "glide plane",
        "options": (
            "Mirrors it, then slides it along the mirror by part of a repeat (usually half)",
            "Turns it, then slides it along the turning axis",
            "Mirrors it twice",
            "I don't know yet",
        ),
        "answer": 0,
    },
    {
        "id": "lattice_cscl",
        "tag": "lattice versus structure",
        "options": (
            "Yes, there is an ion at the centre",
            "No: the ion at the centre is a different kind",
            "I don't know yet",
        ),
        "answer": 1,
    },
)

FULL_IDS = tuple(item["id"] for item in ITEMS)
INTRO_IDS = ("order4", "order6", "on_element", "handedness", "inversion")
INTRO_SET = frozenset(INTRO_IDS)
ITEM_BY_ID = {item["id"]: item for item in ITEMS}
VALID_PHASES = frozenset(("pre", "post", "pre_intro", "post_intro"))
FORMULA_PREFIXES = frozenset(("=", "+", "-", "@", "\t", "\r"))

TESTS_COLUMNS = (
    "participant",
    "phase",
    "item",
    "tag",
    "choice",
    "correct",
    "time",
    "scope",
)
PREDICTIONS_COLUMNS = (
    "participant",
    "region",
    "guess",
    "actual",
    "operations",
    "correct",
    "time",
)
DISCOVERIES_COLUMNS = ("participant", "discovery")


def unescape_csv_string(value):
    """Reverses A.csv_field leading-apostrophe formula neutralization.

    Args:
        value: Raw string decoded by an RFC 4180 CSV reader.

    Returns:
        Original unescaped string with any synthetic leading ``'`` removed
        when followed by ``=``, ``+``, ``-``, ``@``, ``\\t``, or ``\\r``.
    """
    if len(value) >= 2 and value[0] == "'" and value[1] in FORMULA_PREFIXES:
        return value[1:]
    return value


def resolve_tests_path(raw_path):
    """Resolves a tests CSV file path (or world directory containing one)."""
    path = Path(raw_path)
    if path.is_dir():
        for name in ("crystalminer_tests.csv", "tests.csv"):
            candidate = path / name
            if candidate.is_file():
                return candidate
        raise FileNotFoundError(
            f"No crystalminer_tests.csv or tests.csv found in directory: {path}"
        )
    if not path.is_file():
        raise FileNotFoundError(f"Tests CSV file not found: {path}")
    return path


def discover_sibling_csv(tests_path, kind):
    """Auto-discovers matching predictions/discoveries CSV beside tests_path.

    Supports both ``crystalminer_tests[_<tag>].csv`` (written by ``/exportdata``)
    and ``tests[_<tag>].csv``, preserving any ``_<tag>`` suffix so tagged exports
    never mix with untagged or differently tagged files.
    """
    name = tests_path.name
    if not name.endswith(".csv"):
        return None
    stem = name[:-4]
    if stem == "crystalminer_tests" or stem.startswith("crystalminer_tests_"):
        suffix = stem[len("crystalminer_tests"):]
        candidate = tests_path.parent / f"crystalminer_{kind}{suffix}.csv"
        return candidate if candidate.is_file() else None
    if stem == "tests" or stem.startswith("tests_"):
        suffix = stem[len("tests"):]
        for prefix in ("", "crystalminer_"):
            candidate = tests_path.parent / f"{prefix}{kind}{suffix}.csv"
            if candidate.is_file():
                return candidate
    return None


def _read_csv_rows(path, required_columns):
    """Reads an RFC 4180 CSV file with newline='' and validates header columns."""
    with path.open("r", encoding="utf-8", newline="") as handle:
        reader = csv.reader(handle)
        try:
            header = next(reader)
        except StopIteration as exc:
            raise ValueError(f"Empty CSV file (missing header): {path}") from exc
        col_index = {name: idx for idx, name in enumerate(header)}
        missing = [col for col in required_columns if col not in col_index]
        if missing:
            raise ValueError(
                f"{path}: missing required CSV columns: {', '.join(missing)}"
            )
        rows = []
        for line_num, row in enumerate(reader, start=2):
            if not row:
                continue
            if len(row) != len(header):
                raise ValueError(
                    f"{path}:{line_num}: expected {len(header)} columns, got {len(row)}"
                )
            rows.append((line_num, row))
    return col_index, rows


def _parse_int(raw, path, line_num, field_name):
    """Parses an integer CSV column without stripping negative signs."""
    try:
        val = int(raw)
    except ValueError as exc:
        raise ValueError(
            f"{path}:{line_num}: invalid integer in '{field_name}': {raw!r}"
        ) from exc
    return val


def load_tests_csv(path):
    """Loads participant phase/item response records from tests.csv."""
    col, rows = _read_csv_rows(path, TESTS_COLUMNS)
    records = {}
    row_count = 0
    for line_num, row in rows:
        participant = unescape_csv_string(row[col["participant"]])
        phase = unescape_csv_string(row[col["phase"]])
        item_id = unescape_csv_string(row[col["item"]])
        tag = unescape_csv_string(row[col["tag"]])
        scope = unescape_csv_string(row[col["scope"]])
        choice = _parse_int(row[col["choice"]], path, line_num, "choice")
        correct_int = _parse_int(row[col["correct"]], path, line_num, "correct")
        time_val = _parse_int(row[col["time"]], path, line_num, "time")

        if not participant:
            raise ValueError(f"{path}:{line_num}: empty participant ID")
        if phase not in VALID_PHASES:
            raise ValueError(f"{path}:{line_num}: invalid phase {phase!r}")
        if correct_int not in (0, 1):
            raise ValueError(
                f"{path}:{line_num}: 'correct' must be 0 or 1, got {correct_int}"
            )
        if choice < 0:
            raise ValueError(
                f"{path}:{line_num}: negative choice index {choice}"
            )
        item_meta = ITEM_BY_ID.get(item_id)
        if item_meta is None:
            raise ValueError(f"{path}:{line_num}: unknown item {item_id!r}")
        if choice >= len(item_meta["options"]):
            raise ValueError(
                f"{path}:{line_num}: choice {choice} out of range for {item_id}"
            )
        expected_correct = 1 if choice == item_meta["answer"] else 0
        if correct_int != expected_correct:
            raise ValueError(
                f"{path}:{line_num}: 'correct' ({correct_int}) does not match "
                f"choice {choice} for {item_id} (expected {expected_correct})"
            )

        rec = records.get(participant)
        if rec is None:
            rec = {
                "id": participant,
                "pre": {},
                "post": {},
                "pre_intro": {},
                "post_intro": {},
            }
            records[participant] = rec
        rec[phase][item_id] = {
            "choice": choice,
            "correct": correct_int == 1,
            "time": time_val,
            "tag": tag,
            "scope": scope,
        }
        row_count += 1
    return records, row_count


def _summarize_prediction_entries(entries):
    """Computes overall, special-position, and per-region stats for prediction entries."""
    total = len(entries)
    correct_total = 0
    special_total = 0
    special_correct = 0
    participants = set()
    region_counts = {}

    for entry in entries:
        participants.add(entry["participant"])
        if entry["is_correct"]:
            correct_total += 1
        if entry["is_special"]:
            special_total += 1
            if entry["is_correct"]:
                special_correct += 1

        region = entry["region"]
        bucket = region_counts.get(region)
        if bucket is None:
            bucket = {"total": 0, "correct": 0}
            region_counts[region] = bucket
        bucket["total"] += 1
        if entry["is_correct"]:
            bucket["correct"] += 1

    by_region = {}
    for region in sorted(region_counts):
        r_tot = region_counts[region]["total"]
        r_cor = region_counts[region]["correct"]
        by_region[region] = {
            "total": r_tot,
            "correct": r_cor,
            "accuracy": (r_cor / r_tot) if r_tot > 0 else None,
            "pct_correct": (100.0 * r_cor / r_tot) if r_tot > 0 else None,
        }

    return {
        "total": total,
        "participants": len(participants),
        "correct": correct_total,
        "accuracy": (correct_total / total) if total > 0 else None,
        "pct_correct": (100.0 * correct_total / total) if total > 0 else None,
        "special_position_total": special_total,
        "special_position_correct": special_correct,
        "by_region": by_region,
    }


def load_predictions_csv(path):
    """Loads and summarizes in-world multiplicity predictions from predictions.csv.

    Preserves all raw submitted predictions and reports two separate summaries:
      - ``first_attempt``: first submitted prediction per (participant, region),
        selected by earliest timestamp with CSV row order as tie-breaker.
      - ``all_attempts``: every submitted prediction, including repeated attempts
        requested via ``/predict`` (also exposed at top level for compatibility).
    Dismissed prompts (Esc/close without choosing an option) write no CSV row.
    """
    col, rows = _read_csv_rows(path, PREDICTIONS_COLUMNS)
    all_entries = []
    first_by_pair = {}
    repeat_participants = set()

    for row_index, (line_num, row) in enumerate(rows):
        participant = unescape_csv_string(row[col["participant"]])
        region = unescape_csv_string(row[col["region"]])
        guess = _parse_int(row[col["guess"]], path, line_num, "guess")
        actual = _parse_int(row[col["actual"]], path, line_num, "actual")
        operations = _parse_int(
            row[col["operations"]], path, line_num, "operations"
        )
        correct_int = _parse_int(row[col["correct"]], path, line_num, "correct")
        timestamp = _parse_int(row[col["time"]], path, line_num, "time")

        if not participant:
            raise ValueError(f"{path}:{line_num}: empty participant ID")
        if correct_int not in (0, 1):
            raise ValueError(
                f"{path}:{line_num}: 'correct' must be 0 or 1, got {correct_int}"
            )
        entry = {
            "participant": participant,
            "region": region,
            "is_correct": (correct_int == 1) and (guess == actual),
            "is_special": actual < operations,
            "order_key": (timestamp, row_index),
        }
        all_entries.append(entry)

        pair_key = (participant, region)
        prev = first_by_pair.get(pair_key)
        if prev is None:
            first_by_pair[pair_key] = entry
        else:
            repeat_participants.add(participant)
            if entry["order_key"] < prev["order_key"]:
                first_by_pair[pair_key] = entry

    first_summary = _summarize_prediction_entries(list(first_by_pair.values()))
    all_summary = _summarize_prediction_entries(all_entries)

    return {
        "total": all_summary["total"],
        "participants": all_summary["participants"],
        "correct": all_summary["correct"],
        "accuracy": all_summary["accuracy"],
        "pct_correct": all_summary["pct_correct"],
        "special_position_total": all_summary["special_position_total"],
        "special_position_correct": all_summary["special_position_correct"],
        "by_region": all_summary["by_region"],
        "first_attempt": first_summary,
        "all_attempts": all_summary,
        "repeated_attempts": all_summary["total"] - first_summary["total"],
        "participants_with_repeats": len(repeat_participants),
    }


def load_discoveries_csv(path):
    """Loads and summarizes Gallery 3 clue discoveries from discoveries.csv."""
    col, rows = _read_csv_rows(path, DISCOVERIES_COLUMNS)
    total = 0
    by_disc = {}
    by_part = {}
    seen_pairs = set()

    for line_num, row in rows:
        participant = unescape_csv_string(row[col["participant"]])
        discovery = unescape_csv_string(row[col["discovery"]])
        if not participant:
            raise ValueError(f"{path}:{line_num}: empty participant ID")
        if not discovery:
            raise ValueError(f"{path}:{line_num}: empty discovery ID")
        pair = (participant, discovery)
        if pair in seen_pairs:
            continue
        seen_pairs.add(pair)
        total += 1
        by_disc[discovery] = by_disc.get(discovery, 0) + 1
        by_part.setdefault(participant, []).append(discovery)

    return {
        "total": total,
        "participants": len(by_part),
        "by_discovery": {k: by_disc[k] for k in sorted(by_disc)},
        "by_participant": {
            pid: sorted(by_part[pid]) for pid in sorted(by_part)
        },
    }


def normalized_change(pre, post, max_score):
    """Marx & Cummings (2007) symmetric individual normalized change c in [-1, 1]."""
    if (
        max_score <= 0
        or pre < 0
        or post < 0
        or pre > max_score
        or post > max_score
    ):
        return None
    if post > pre:
        return (post - pre) / (max_score - pre)
    if post < pre:
        return (post - pre) / pre
    if pre == 0 or pre == max_score:
        return None
    return 0.0


def _phase_complete(rec, phase, item_ids):
    bucket = rec[phase]
    return bool(item_ids) and all(item_id in bucket for item_id in item_ids)


def _phase_answered_count(rec, phase, item_ids):
    bucket = rec[phase]
    return sum(1 for item_id in item_ids if item_id in bucket)


def _phase_score(rec, phase, item_ids):
    bucket = rec[phase]
    return sum(
        1 for item_id in item_ids if item_id in bucket and bucket[item_id]["correct"]
    )


def _excl_entry(participants):
    ordered = sorted(participants)
    return {"count": len(ordered), "participants": ordered}


def compute_global_incompletes(records):
    """Identifies incomplete phase attempts and F01-ineligible partial full pre-tests."""
    inc_pre = []
    inc_post = []
    inc_pre_intro = []
    inc_post_intro = []
    inc_full_pre_for_intro = []

    for pid in sorted(records):
        rec = records[pid]
        n_pre_ans = _phase_answered_count(rec, "pre", FULL_IDS)
        n_post_ans = _phase_answered_count(rec, "post", FULL_IDS)
        n_pre_i_ans = _phase_answered_count(rec, "pre_intro", INTRO_IDS)
        n_post_i_ans = _phase_answered_count(rec, "post_intro", INTRO_IDS)

        if 0 < n_pre_ans < len(FULL_IDS):
            inc_pre.append(pid)
        if 0 < n_post_ans < len(FULL_IDS):
            inc_post.append(pid)
        if 0 < n_pre_i_ans < len(INTRO_IDS):
            inc_pre_intro.append(pid)
        if 0 < n_post_i_ans < len(INTRO_IDS):
            inc_post_intro.append(pid)

        # F01: completed post_intro without complete pre_intro, where full pre
        # was started (e.g. 5/11 items) but not completed across all 11 items.
        if (
            n_post_i_ans == len(INTRO_IDS)
            and n_pre_i_ans < len(INTRO_IDS)
            and 0 < n_pre_ans < len(FULL_IDS)
        ):
            inc_full_pre_for_intro.append(pid)

    return {
        "incomplete_pre": _excl_entry(inc_pre),
        "incomplete_post": _excl_entry(inc_post),
        "incomplete_pre_intro": _excl_entry(inc_pre_intro),
        "incomplete_post_intro": _excl_entry(inc_post_intro),
        "incomplete_full_pre_for_intro": _excl_entry(inc_full_pre_for_intro),
    }


def summarize_scope(records, scope, global_incompletes):
    """Computes scope summary, participant table, item frequencies, and exclusions."""
    if scope == "full":
        scope_items = ITEMS
        scope_ids = FULL_IDS
    elif scope == "intro":
        scope_items = tuple(item for item in ITEMS if item["id"] in INTRO_SET)
        scope_ids = INTRO_IDS
    else:
        raise ValueError(f"Unknown scope: {scope!r}")

    max_score = len(scope_ids)
    n_pre = 0
    n_post = 0
    n_paired = 0
    n_reconstructed = 0
    sum_pre = 0
    sum_post = 0
    pair_pre = 0
    pair_post = 0
    sum_change = 0.0
    n_change = 0

    participants_table = []
    unpaired_pre_only = []
    unpaired_post_only = []
    floor_ties = []
    ceiling_ties = []

    pre_item_tallies = {
        item["id"]: [0] * len(item["options"]) for item in scope_items
    }
    post_item_tallies = {
        item["id"]: [0] * len(item["options"]) for item in scope_items
    }
    pre_item_correct = {item["id"]: 0 for item in scope_items}
    post_item_correct = {item["id"]: 0 for item in scope_items}
    paired_pre_correct = {item["id"]: 0 for item in scope_items}
    paired_post_correct = {item["id"]: 0 for item in scope_items}

    for pid in sorted(records):
        rec = records[pid]
        reconstructed = False
        if scope == "intro":
            post_phase = "post_intro"
            post_done = _phase_complete(rec, post_phase, INTRO_IDS)
            if _phase_complete(rec, "pre_intro", INTRO_IDS):
                pre_done = True
                pre_phase = "pre_intro"
            elif post_done and _phase_complete(rec, "pre", FULL_IDS):
                pre_done = True
                pre_phase = "pre"
                reconstructed = True
            else:
                pre_done = False
                pre_phase = "pre_intro"
        else:
            pre_phase = "pre"
            post_phase = "post"
            pre_done = _phase_complete(rec, pre_phase, FULL_IDS)
            post_done = _phase_complete(rec, post_phase, FULL_IDS)

        pre_score = _phase_score(rec, pre_phase, scope_ids) if pre_done else None
        post_score = (
            _phase_score(rec, post_phase, scope_ids) if post_done else None
        )

        if pre_done:
            n_pre += 1
            sum_pre += pre_score
            for item_id in scope_ids:
                ans = rec[pre_phase][item_id]
                pre_item_tallies[item_id][ans["choice"]] += 1
                if ans["correct"]:
                    pre_item_correct[item_id] += 1

        if post_done:
            n_post += 1
            sum_post += post_score
            for item_id in scope_ids:
                ans = rec[post_phase][item_id]
                post_item_tallies[item_id][ans["choice"]] += 1
                if ans["correct"]:
                    post_item_correct[item_id] += 1

        c_val = None
        if pre_done and post_done:
            n_paired += 1
            if reconstructed:
                n_reconstructed += 1
            pair_pre += pre_score
            pair_post += post_score
            c_val = normalized_change(pre_score, post_score, max_score)
            if c_val is not None and math.isfinite(c_val):
                n_change += 1
                sum_change += c_val
            elif pre_score == 0 and post_score == 0:
                floor_ties.append(pid)
            elif pre_score == max_score and post_score == max_score:
                ceiling_ties.append(pid)

            for item_id in scope_ids:
                if rec[pre_phase][item_id]["correct"]:
                    paired_pre_correct[item_id] += 1
                if rec[post_phase][item_id]["correct"]:
                    paired_post_correct[item_id] += 1
        elif pre_done and not post_done:
            unpaired_pre_only.append(pid)
        elif post_done and not pre_done:
            unpaired_post_only.append(pid)

        if pre_done or post_done:
            participants_table.append(
                {
                    "participant": pid,
                    "baseline_phase": pre_phase if pre_done else None,
                    "reconstructed_from_full": reconstructed,
                    "pre_score": pre_score,
                    "post_score": post_score,
                    "delta": (
                        (post_score - pre_score)
                        if (pre_done and post_done)
                        else None
                    ),
                    "paired": pre_done and post_done,
                    "normalized_change": c_val,
                }
            )

    mean_pre = (sum_pre / n_pre) if n_pre > 0 else None
    mean_post = (sum_post / n_post) if n_post > 0 else None
    paired_mean_pre = (pair_pre / n_paired) if n_paired > 0 else None
    paired_mean_post = (pair_post / n_paired) if n_paired > 0 else None

    hake_gain = None
    if paired_mean_pre is not None and max_score > 0 and paired_mean_pre < max_score:
        hake_gain = (paired_mean_post - paired_mean_pre) / (
            max_score - paired_mean_pre
        )
    n_gain = n_paired if hake_gain is not None else 0
    mean_change = (sum_change / n_change) if n_change > 0 else None

    item_frequencies = []
    for item in scope_items:
        iid = item["id"]
        n_opts = len(item["options"])
        pre_counts = pre_item_tallies[iid]
        post_counts = post_item_tallies[iid]
        pre_cor = pre_item_correct[iid]
        post_cor = post_item_correct[iid]
        p_pre_cor = paired_pre_correct[iid]
        p_post_cor = paired_post_correct[iid]

        item_frequencies.append(
            {
                "id": iid,
                "tag": item["tag"],
                "answer": item["answer"],
                "options": list(item["options"]),
                "pre": {
                    "n": n_pre,
                    "correct": pre_cor,
                    "accuracy": (pre_cor / n_pre) if n_pre > 0 else None,
                    "pct_correct": (
                        (100.0 * pre_cor / n_pre) if n_pre > 0 else None
                    ),
                    "idk": pre_counts[n_opts - 1],
                    "choice_counts": pre_counts,
                    "choices": {
                        str(idx): count for idx, count in enumerate(pre_counts)
                    },
                },
                "post": {
                    "n": n_post,
                    "correct": post_cor,
                    "accuracy": (post_cor / n_post) if n_post > 0 else None,
                    "pct_correct": (
                        (100.0 * post_cor / n_post) if n_post > 0 else None
                    ),
                    "idk": post_counts[n_opts - 1],
                    "choice_counts": post_counts,
                    "choices": {
                        str(idx): count for idx, count in enumerate(post_counts)
                    },
                },
                "paired": {
                    "n": n_paired,
                    "pre_correct": p_pre_cor,
                    "post_correct": p_post_cor,
                    "pre_pct_correct": (
                        (100.0 * p_pre_cor / n_paired)
                        if n_paired > 0
                        else None
                    ),
                    "post_pct_correct": (
                        (100.0 * p_post_cor / n_paired)
                        if n_paired > 0
                        else None
                    ),
                },
            }
        )

    ties_all = sorted(floor_ties + ceiling_ties)
    excluded = {
        "incomplete_pre": global_incompletes["incomplete_pre"],
        "incomplete_post": global_incompletes["incomplete_post"],
        "incomplete_pre_intro": global_incompletes["incomplete_pre_intro"],
        "incomplete_post_intro": global_incompletes["incomplete_post_intro"],
        "unpaired_pre_only": _excl_entry(unpaired_pre_only),
        "unpaired_post_only": _excl_entry(unpaired_post_only),
        "marx_cummings_floor_ceiling_ties": _excl_entry(ties_all),
        "floor_ties": _excl_entry(floor_ties),
        "ceiling_ties": _excl_entry(ceiling_ties),
    }
    if scope == "intro":
        excluded["incomplete_full_pre_for_intro"] = global_incompletes[
            "incomplete_full_pre_for_intro"
        ]

    supp_note = (
        "Supplementary descriptive metrics only: on the 5-item formative intro "
        "scope, 1 item equals 20 percentage points. Report raw scores, "
        "item-level response frequencies, paired participant counts, and "
        "excluded observations as primary outcomes."
        if scope == "intro"
        else "Supplementary descriptive metrics only; report raw scores, "
        "item-level response frequencies, paired participant counts, and "
        "excluded observations as primary outcomes."
    )

    return {
        "scope": scope,
        "items": max_score,
        "n_pre": n_pre,
        "n_post": n_post,
        "n_paired": n_paired,
        "n_reconstructed_from_full": n_reconstructed,
        "mean_pre": mean_pre,
        "mean_post": mean_post,
        "paired_mean_pre": paired_mean_pre,
        "paired_mean_post": paired_mean_post,
        "hake_gain": hake_gain,
        "mean_gain": hake_gain,
        "n_gain": n_gain,
        "mean_change": mean_change,
        "n_change": n_change,
        "supplementary_normalized_metrics": {
            "note": supp_note,
            "hake_gain": hake_gain,
            "n_gain": n_gain,
            "mean_change": mean_change,
            "n_change": n_change,
        },
        "participants": participants_table,
        "item_frequencies": item_frequencies,
        "excluded": excluded,
    }


def analyze_exports(tests_path, predictions_path=None, discoveries_path=None):
    """Runs full reference analysis across exported crystalminer CSV files."""
    records, row_count = load_tests_csv(tests_path)
    global_incompletes = compute_global_incompletes(records)

    full_summary = summarize_scope(records, "full", global_incompletes)
    intro_summary = summarize_scope(records, "intro", global_incompletes)

    predictions = (
        load_predictions_csv(predictions_path)
        if predictions_path is not None
        else None
    )
    discoveries = (
        load_discoveries_csv(discoveries_path)
        if discoveries_path is not None
        else None
    )

    return {
        "files": {
            "tests": str(tests_path),
            "predictions": (
                str(predictions_path) if predictions_path is not None else None
            ),
            "discoveries": (
                str(discoveries_path) if discoveries_path is not None else None
            ),
        },
        "item_bank": {
            "full_ids": list(FULL_IDS),
            "intro_ids": list(INTRO_IDS),
            "items": [
                {
                    "id": item["id"],
                    "tag": item["tag"],
                    "intro": item["id"] in INTRO_SET,
                    "answer": item["answer"],
                    "options": list(item["options"]),
                }
                for item in ITEMS
            ],
        },
        "total_test_rows": row_count,
        "total_test_participants": len(records),
        "scopes": {
            "full": full_summary,
            "intro": intro_summary,
        },
        "excluded": global_incompletes,
        "predictions": predictions,
        "discoveries": discoveries,
    }


def _fmt_num(val, digits=2):
    if val is None:
        return "n/a"
    return f"{val:.{digits}f}"


def _fmt_pct(val):
    if val is None:
        return "n/a"
    return f"{val:.1f}%"


def _fmt_excl(entry):
    if entry["count"] == 0:
        return "0"
    return f"{entry['count']} ({', '.join(entry['participants'])})"


def format_markdown_report(report):
    """Renders a human-readable Markdown report from analyze_exports output."""
    lines = ["# crystalminer Assessment Analysis Report", ""]
    files = report["files"]
    lines.append(f"- Tests CSV: `{files['tests']}` "
                 f"({report['total_test_rows']} rows, "
                 f"{report['total_test_participants']} participants)")
    if files["predictions"] is not None:
        lines.append(f"- Predictions CSV: `{files['predictions']}`")
    if files["discoveries"] is not None:
        lines.append(f"- Discoveries CSV: `{files['discoveries']}`")
    lines.append("")

    for scope_key, title in (
        ("full", "Full Curriculum Scope (`full`, 11 items)"),
        ("intro", "Introductory Lesson Scope (`intro`, 5 formative items)"),
    ):
        sc = report["scopes"][scope_key]
        max_items = sc["items"]
        lines.append(f"## {title}")
        lines.append("")
        if scope_key == "intro":
            lines.append(
                "> Note (formative 5-item granularity): Each item shifts an "
                "individual score by 20 percentage points. Treat raw scores, "
                "paired counts, item-level response frequencies, and excluded "
                "observations below as primary outcomes."
            )
            lines.append("")

        lines.append("### Primary Raw Score & Pairing Summary")
        lines.append("")
        lines.append(f"- Items: {max_items}")
        lines.append(
            f"- Completed baselines (`n_pre`): {sc['n_pre']} "
            f"(mean raw score: {_fmt_num(sc['mean_pre'])} / {max_items})"
        )
        lines.append(
            f"- Completed post-tests (`n_post`): {sc['n_post']} "
            f"(mean raw score: {_fmt_num(sc['mean_post'])} / {max_items})"
        )
        pair_line = (
            f"- Paired learners (`n_paired`): {sc['n_paired']} "
            f"(paired pre mean: {_fmt_num(sc['paired_mean_pre'])} / {max_items}; "
            f"paired post mean: {_fmt_num(sc['paired_mean_post'])} / {max_items})"
        )
        lines.append(pair_line)
        if scope_key == "intro":
            lines.append(
                f"- Intro baselines reconstructed from complete 11-item `pre` "
                f"(`n_reconstructed_from_full`): {sc['n_reconstructed_from_full']}"
            )
        lines.append("")

        lines.append("### Per-Participant Raw Pre / Post / Delta")
        lines.append("")
        if not sc["participants"]:
            lines.append("_No completed baselines or post-tests in this scope._")
        else:
            lines.append("| Participant | Baseline | Pre | Post | Delta |")
            lines.append("|---|---|---:|---:|---:|")
            for p in sc["participants"]:
                b_label = p["baseline_phase"] or "-"
                if p["reconstructed_from_full"]:
                    b_label = "pre (11/11->5)"
                pre_s = (
                    f"{p['pre_score']}/{max_items}"
                    if p["pre_score"] is not None
                    else "-"
                )
                post_s = (
                    f"{p['post_score']}/{max_items}"
                    if p["post_score"] is not None
                    else "-"
                )
                delta_s = (
                    f"{p['delta']:+d}" if p["delta"] is not None else "-"
                )
                lines.append(
                    f"| `{p['participant']}` | `{b_label}` | {pre_s} | {post_s} | {delta_s} |"
                )
        lines.append("")

        lines.append("### Item-Level Response Frequencies & Accuracy")
        lines.append("")
        lines.append(
            "| Item | Tag | Correct Opt | Pre Correct (%) | Pre Choices (0..k) | "
            "Post Correct (%) | Post Choices (0..k) |"
        )
        lines.append("|---|---|---:|---:|---|---:|---|")
        for item in sc["item_frequencies"]:
            pre_i = item["pre"]
            post_i = item["post"]
            pre_c_str = ", ".join(
                f"{idx}:{cnt}"
                for idx, cnt in enumerate(pre_i["choice_counts"])
            )
            post_c_str = ", ".join(
                f"{idx}:{cnt}"
                for idx, cnt in enumerate(post_i["choice_counts"])
            )
            pre_acc = (
                f"{pre_i['correct']}/{pre_i['n']} ({_fmt_pct(pre_i['pct_correct'])})"
            )
            post_acc = (
                f"{post_i['correct']}/{post_i['n']} ({_fmt_pct(post_i['pct_correct'])})"
            )
            lines.append(
                f"| `{item['id']}` | {item['tag']} | `{item['answer']}` | "
                f"{pre_acc} | `{pre_c_str}` | {post_acc} | `{post_c_str}` |"
            )
        lines.append("")

        lines.append("### Excluded & Incomplete Observations")
        lines.append("")
        ex = sc["excluded"]
        lines.append(
            f"- Incomplete `pre` (1..10 of 11): {_fmt_excl(ex['incomplete_pre'])}"
        )
        lines.append(
            f"- Incomplete `post` (1..10 of 11): {_fmt_excl(ex['incomplete_post'])}"
        )
        lines.append(
            f"- Incomplete `pre_intro` (1..4 of 5): {_fmt_excl(ex['incomplete_pre_intro'])}"
        )
        lines.append(
            f"- Incomplete `post_intro` (1..4 of 5): {_fmt_excl(ex['incomplete_post_intro'])}"
        )
        if scope_key == "intro":
            lines.append(
                f"- Incomplete full `pre` rejected as `intro` baseline (F01): "
                f"{_fmt_excl(ex['incomplete_full_pre_for_intro'])}"
            )
        lines.append(
            f"- Unpaired pre-only in `{scope_key}`: {_fmt_excl(ex['unpaired_pre_only'])}"
        )
        lines.append(
            f"- Unpaired post-only in `{scope_key}`: {_fmt_excl(ex['unpaired_post_only'])}"
        )
        lines.append(
            f"- Marx-Cummings floor/ceiling ties excluded from `mean_change` "
            f"(`0->0`: {ex['floor_ties']['count']}, "
            f"`{max_items}->{max_items}`: {ex['ceiling_ties']['count']}): "
            f"{_fmt_excl(ex['marx_cummings_floor_ceiling_ties'])}"
        )
        lines.append("")

        lines.append("### Supplementary Descriptive Normalized Metrics")
        lines.append("")
        lines.append(f"_{sc['supplementary_normalized_metrics']['note']}_")
        lines.append("")
        lines.append(
            f"- Hake (1998) class-average normalized gain `<g>` "
            f"(`n_gain = {sc['n_gain']}`): {_fmt_num(sc['hake_gain'], 4)}"
        )
        lines.append(
            f"- Marx & Cummings (2007) mean symmetric normalized change `c` "
            f"(`n_change = {sc['n_change']}`): {_fmt_num(sc['mean_change'], 4)}"
        )
        lines.append("")

    if report["predictions"] is not None:
        pred = report["predictions"]
        first = pred["first_attempt"]
        all_att = pred["all_attempts"]
        lines.append("## Multiplicity Predictions Summary")
        lines.append("")
        lines.append(
            "_Raw predictions preserve every submitted attempt. First-attempt "
            "accuracy counts only the earliest submitted prediction per "
            "(participant, region); repeated `/predict` attempts are reported "
            "separately under all-attempt accuracy. Dismissed prompts (`Esc`) "
            "write no CSV rows._"
        )
        lines.append("")
        lines.append(
            f"- First-attempt accuracy (first submission per participant and "
            f"region): {first['correct']}/{first['total']} "
            f"({_fmt_pct(first['pct_correct'])}) across "
            f"{first['participants']} participants"
        )
        if first["special_position_total"] > 0:
            sp_first_pct = (
                100.0
                * first["special_position_correct"]
                / first["special_position_total"]
            )
            lines.append(
                f"- First-attempt special-position placements (`actual < operations`): "
                f"{first['special_position_correct']}/{first['special_position_total']} "
                f"({sp_first_pct:.1f}%)"
            )
        lines.append(
            f"- All-attempt accuracy (all submitted predictions): "
            f"{all_att['correct']}/{all_att['total']} "
            f"({_fmt_pct(all_att['pct_correct'])}); repeated attempts: "
            f"{pred['repeated_attempts']} across "
            f"{pred['participants_with_repeats']} participants"
        )
        if all_att["special_position_total"] > 0:
            sp_all_pct = (
                100.0
                * all_att["special_position_correct"]
                / all_att["special_position_total"]
            )
            lines.append(
                f"- All-attempt special-position placements (`actual < operations`): "
                f"{all_att['special_position_correct']}/{all_att['special_position_total']} "
                f"({sp_all_pct:.1f}%)"
            )
        if all_att["by_region"]:
            lines.append("")
            lines.append(
                "| Region | First-Attempt Correct / Total | First-Attempt Accuracy | "
                "All-Attempt Correct / Total | All-Attempt Accuracy |"
            )
            lines.append("|---|---:|---:|---:|---:|")
            for region, all_info in all_att["by_region"].items():
                f_info = first["by_region"][region]
                lines.append(
                    f"| `{region}` | {f_info['correct']}/{f_info['total']} | "
                    f"{_fmt_pct(f_info['pct_correct'])} | "
                    f"{all_info['correct']}/{all_info['total']} | "
                    f"{_fmt_pct(all_info['pct_correct'])} |"
                )
        lines.append("")

    if report["discoveries"] is not None:
        disc = report["discoveries"]
        lines.append("## Gallery 3 Clue Discoveries Summary")
        lines.append("")
        lines.append(
            f"- Total discoveries: {disc['total']} across "
            f"{disc['participants']} participants"
        )
        if disc["by_discovery"]:
            lines.append("")
            lines.append("| Discovery | Count |")
            lines.append("|---|---:|")
            for did, count in disc["by_discovery"].items():
                lines.append(f"| `{did}` | {count} |")
        lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def build_arg_parser():
    """Builds the command-line argument parser."""
    parser = argparse.ArgumentParser(
        description=(
            "Analyze exported crystalminer assessment CSVs (tests, predictions, "
            "and discoveries) using exact assess.lua pairing and scoring rules."
        )
    )
    parser.add_argument(
        "tests_csv",
        help=(
            "Path to crystalminer_tests[_<tag>].csv or tests[_<tag>].csv "
            "(or a world directory containing one)."
        ),
    )
    parser.add_argument(
        "--predictions",
        help="Optional explicit path to predictions CSV (overrides auto-discovery).",
    )
    parser.add_argument(
        "--discoveries",
        help="Optional explicit path to discoveries CSV (overrides auto-discovery).",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        dest="as_json",
        help="Emit structured JSON summary instead of Markdown text.",
    )
    return parser


def main(argv=None):
    """CLI entry point."""
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    try:
        tests_path = resolve_tests_path(args.tests_csv)
        if args.predictions is not None:
            predictions_path = Path(args.predictions)
            if not predictions_path.is_file():
                raise FileNotFoundError(
                    f"Predictions CSV file not found: {predictions_path}"
                )
        else:
            predictions_path = discover_sibling_csv(tests_path, "predictions")

        if args.discoveries is not None:
            discoveries_path = Path(args.discoveries)
            if not discoveries_path.is_file():
                raise FileNotFoundError(
                    f"Discoveries CSV file not found: {discoveries_path}"
                )
        else:
            discoveries_path = discover_sibling_csv(tests_path, "discoveries")

        report = analyze_exports(
            tests_path,
            predictions_path=predictions_path,
            discoveries_path=discoveries_path,
        )
    except (OSError, ValueError) as exc:
        sys.stderr.write(f"error: {exc}\n")
        return 1

    if args.as_json:
        sys.stdout.write(json.dumps(report, indent=2) + "\n")
    else:
        sys.stdout.write(format_markdown_report(report))
    return 0


if __name__ == "__main__":
    sys.exit(main())
