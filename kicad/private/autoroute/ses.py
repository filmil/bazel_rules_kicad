# SPDX-License-Identifier: Apache-2.0
"""Imports Freerouting's session (the routed copper) into a board.

    python3 ses.py --board B.kicad_pcb --ses B.ses --out R.kicad_pcb \\
        --report R.md [--allow_unrouted] [--dsn B.dsn --label //pkg:name]
    python3 ses.py --selftest

KiCad's own Python runs it. The importer gives each new track and via a
new UUID; the generator is seeded first, from a hash of the board and the
session, so the same inputs give the same UUIDs and other inputs others. Unless --allow_unrouted, a connection left unrouted fails.

Freerouting writes a net name bare when KiCad's export quoted it only
for being unusual, such as IN|SIDE, and KiCad's session reader then
rejects the whole file. Every bare net name is quoted before the import.

With --dsn, the session must have been routed for the board's current
placement: every component of the DSN's placement in the session's, at
the same place, side and rotation, and no other. A session committed to
the source tree goes stale when a part moves; the import then fails and
says how to route again. --label names the target in that message.
--selftest checks the placement reader and comparison, and exits.

The report is Markdown, for a person: per net, the track length on each
copper layer, the tracks and the vias, and the connections left unrouted.
"""

import argparse
import hashlib
import os
import re
import sys
import tempfile

# KiCad's own Python has pcbnew; --selftest needs only the placement code.
try:
    import pcbnew
except ImportError:
    pcbnew = None

# Specctra's units, in millimetres.
_UNIT_MM = {"um": 0.001, "mm": 1.0, "cm": 10.0, "mil": 0.0254, "inch": 25.4}
_RESOLUTION = re.compile(r"\(resolution\s+(\w+)\s+([\d.]+)\)")
_UNIT = re.compile(r"\(unit\s+(\w+)\)")
_PLACE = re.compile(r'\(place\s+("[^"]*"|[^\s()]+)\s+(-?[\d.]+)\s+(-?[\d.]+)\s+(front|back)\s+(-?[\d.]+)')

# Two places within this many millimetres are the same: one step of the
# finest resolution, 0.1 um, and some rounding.
_TOLERANCE_MM = 0.0002


def placement(text, session):
    """A Specctra file's placement: {reference: (x_mm, y_mm, side, rotation)}.

    A DSN gives coordinates in its (unit ...), or else in its resolution's
    steps; a session's placement gives them in the steps of the resolution
    it states.
    """
    start = text.find("(placement")
    if start < 0:
        raise ValueError("no (placement ...) section")
    head = text[:start]
    body = text[start:]
    if session:
        m = _RESOLUTION.search(body)
        if not m:
            raise ValueError("the session's placement has no (resolution ...)")
        scale = _UNIT_MM[m.group(1)] / float(m.group(2))
    else:
        u = _UNIT.search(head)
        if u:
            scale = _UNIT_MM[u.group(1)]
        else:
            m = _RESOLUTION.search(head)
            if not m:
                raise ValueError("the DSN has neither (unit ...) nor (resolution ...)")
            scale = _UNIT_MM[m.group(1)] / float(m.group(2))
    out = {}
    for ref, x, y, side, rot in _PLACE.findall(body):
        out[ref.strip('"')] = (float(x) * scale, float(y) * scale, side, float(rot) % 360.0)
    return out


def placement_changes(dsn, ses):
    """How the DSN's placement differs from the session's, one line each."""
    out = []
    for ref in sorted(set(dsn) | set(ses)):
        if ref not in ses:
            out.append("%s is on the board but not in the session" % ref)
            continue
        if ref not in dsn:
            out.append("%s is in the session but not on the board" % ref)
            continue
        bx, by, bside, brot = dsn[ref]
        sx, sy, sside, srot = ses[ref]
        turn = abs(brot - srot) % 360.0
        if abs(bx - sx) > _TOLERANCE_MM or abs(by - sy) > _TOLERANCE_MM or bside != sside or min(turn, 360.0 - turn) > 0.01:
            out.append("%s is at (%.4f, %.4f) mm, %s, %g deg; the session has (%.4f, %.4f) mm, %s, %g deg" % (
                ref, bx, -by, bside, brot, sx, -sy, sside, srot))
    return out


def selftest():
    """Checks placement() and placement_changes(); exits non-zero on a failure."""
    dsn = """(pcb "b.dsn"
  (resolution um 10)
  (unit um)
  (placement
    (component R_0603
      (place R1 115000.000000 -100000.000000 front 90.000000 (PN 1k))
      (place "R 2" 103675.350000 -100000.000000 back 270.000000)
    )
  )
)"""
    ses = """(session "b"
  (base_design "b")
  (placement
    (resolution um 10)
    (component R_0603
      (place R1 1150000 -1000000 front 90)
      (place "R 2" 1036754 -1000000 back -90)
    )
  )
  (routes (resolution um 10))
)"""
    cases = []
    d, s = placement(dsn, False), placement(ses, True)
    cases.append(("same placement, 0.05 um rounding, -90 = 270 deg", placement_changes(d, s), []))
    cases.append(("DSN in resolution steps", placement_changes(
        placement(dsn.replace("(unit um)", "").replace("115000.000000", "1150000").replace("103675.350000", "1036753.5").replace("-100000.000000", "-1000000"), False), s), []))
    moved = placement(ses.replace("1150000 -1000000", "1150000 -1100000"), True)
    cases.append(("R1 moved 10 mm", len(placement_changes(d, moved)), 1))
    turned = placement(ses.replace("front 90", "front 0"), True)
    cases.append(("R1 turned", len(placement_changes(d, turned)), 1))
    flipped = placement(ses.replace("back -90", "front -90"), True)
    cases.append(("R 2 flipped", len(placement_changes(d, flipped)), 1))
    gone = placement(ses.replace('(place "R 2" 1036754 -1000000 back -90)', ""), True)
    cases.append(("R 2 not in the session", placement_changes(d, gone), ["R 2 is on the board but not in the session"]))
    cases.append(("a session part not on the board", placement_changes(placement(dsn.replace('(place "R 2"', '(place "R 3"'), False), s),
                  ["R 2 is in the session but not on the board", "R 3 is on the board but not in the session"]))
    cases.append(("mils, in steps of 1/1000 mil", placement('(pcb x (resolution mil 1000) (placement (place U1 1000 -2000 front 0)))', False),
                  {"U1": (0.0254, -0.0508, "front", 0.0)}))
    failed = 0
    for name, got, want in cases:
        if isinstance(want, dict):
            ok = set(got) == set(want) and all(
                all(abs(a - b) < 1e-9 if isinstance(a, float) else a == b for a, b in zip(got[k], want[k])) for k in want)
        else:
            ok = got == want
        print("%s: %s" % ("ok" if ok else "FAIL", name))
        if not ok:
            print("  got  %r\n  want %r" % (got, want))
            failed += 1
    try:
        placement("(session x (routes))", True)
        print("FAIL: a session without placement")
        failed += 1
    except ValueError:
        print("ok: a session without placement")
    if failed:
        sys.exit("ses: %d self-test case(s) failed" % failed)


def quote_nets(text):
    """The session with each bare net name, as in (net IN|SIDE, quoted."""
    return re.sub(r'\(net ([^\s"()]+)', lambda m: '(net "%s"' % m.group(1), text)


def report(board, name, left):
    """The routed board, per net, as a Markdown table."""
    nets = {}
    layers = set()
    for t in board.GetTracks():
        net = t.GetNetname() or "(no net)"
        n = nets.setdefault(net, {"len": {}, "tracks": 0, "vias": 0})
        if t.GetClass() == "PCB_VIA":
            n["vias"] += 1
            continue
        layer = board.GetLayerName(t.GetLayer())
        layers.add(layer)
        n["len"][layer] = n["len"].get(layer, 0.0) + pcbnew.ToMM(t.GetLength())
        n["tracks"] += 1
    layers = sorted(layers, key=lambda l: (l != "F.Cu", l != "B.Cu", l))
    out = ["# Routing of %s" % name, ""]
    out.append("Routed by Freerouting; %d connection(s) left unrouted." % left)
    out.append("")
    head = ["Net"] + ["%s (mm)" % l for l in layers] + ["Total (mm)", "Tracks", "Vias"]
    out.append("| " + " | ".join(head) + " |")
    out.append("|" + "|".join(["---"] + ["---:"] * (len(head) - 1)) + "|")
    total = {"len": {}, "tracks": 0, "vias": 0}
    for net in sorted(nets):
        n = nets[net]
        row = [net.replace("|", "\\|")]
        for l in layers:
            v = n["len"].get(l, 0.0)
            total["len"][l] = total["len"].get(l, 0.0) + v
            row.append("%.2f" % v)
        row += ["%.2f" % sum(n["len"].values()), str(n["tracks"]), str(n["vias"])]
        total["tracks"] += n["tracks"]
        total["vias"] += n["vias"]
        out.append("| " + " | ".join(row) + " |")
    row = ["**All**"] + ["%.2f" % total["len"].get(l, 0.0) for l in layers]
    row += ["%.2f" % sum(total["len"].values()), str(total["tracks"]), str(total["vias"])]
    out.append("| " + " | ".join(row) + " |")
    return "\n".join(out) + "\n"


def main(argv):
    p = argparse.ArgumentParser(prog="ses")
    p.add_argument("--selftest", action="store_true")
    p.add_argument("--board")
    p.add_argument("--ses")
    p.add_argument("--out")
    p.add_argument("--report")
    p.add_argument("--allow_unrouted", action="store_true")
    p.add_argument("--dsn")
    p.add_argument("--label", default="the kicad_autoroute target")
    a = p.parse_args(argv)
    if a.selftest:
        selftest()
        return
    for flag in ("board", "ses", "out", "report"):
        if not getattr(a, flag):
            p.error("--%s is required" % flag)
    if a.dsn:
        with open(a.dsn, encoding="utf-8") as f:
            board_places = placement(f.read(), False)
        with open(a.ses, encoding="utf-8") as f:
            ses_places = placement(f.read(), True)
        changes = placement_changes(board_places, ses_places)
        if changes:
            sys.exit(
                "ses: %s was routed for another placement:\n  %s\n"
                "Route the board again: bazel build %s --output_groups=reroute, "
                "then copy the new session (the .fresh.ses file) over %s." % (
                    a.ses, "\n  ".join(changes[:10] + (["..."] if len(changes) > 10 else [])), a.label, a.ses))
    h = hashlib.sha256()
    for path in (a.board, a.ses):
        with open(path, "rb") as f:
            h.update(f.read())
    pcbnew.KIID.SeedGenerator(int.from_bytes(h.digest()[:4], "big"))
    board = pcbnew.LoadBoard(a.board)
    with open(a.ses, encoding="utf-8") as f:
        session = quote_nets(f.read())
    fd, quoted = tempfile.mkstemp(suffix=".ses")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(session)
    if not pcbnew.ImportSpecctraSES(board, quoted):
        sys.exit("ses: KiCad could not import %s" % a.ses)
    board.BuildConnectivity()
    left = board.GetConnectivity().GetUnconnectedCount(False)
    with open(a.report, "w", encoding="utf-8") as f:
        f.write(report(board, os.path.basename(a.out), left))
    if left and not a.allow_unrouted:
        sys.exit("ses: Freerouting left %d connection(s) unrouted" % left)
    if not pcbnew.SaveBoard(a.out, board):
        sys.exit("ses: KiCad could not write %s" % a.out)


if __name__ == "__main__":
    main(sys.argv[1:])
