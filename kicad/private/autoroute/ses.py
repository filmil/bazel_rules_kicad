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

# Two places within this many millimetres are the same: one step of the
# finest resolution, 0.1 um, and some rounding.
_TOLERANCE_MM = 0.0002

# (string_quote ") declares the quote character; it is not a string.
_STRING_QUOTE = re.compile(r'\(string_quote\s+\S\s*\)')
_TOKEN = re.compile(r'\s*(?:(\()|(\))|"([^"]*)"|([^\s()"]+))')


def parse(text):
    """A Specctra file as nested lists of strings."""
    text = _STRING_QUOTE.sub("", text)
    stack = [[]]
    pos = 0
    end = len(text.rstrip())
    while pos < end:
        m = _TOKEN.match(text, pos)
        if not m:
            raise ValueError("cannot read the file at character %d" % pos)
        pos = m.end()
        if m.group(1):
            stack.append([])
        elif m.group(2):
            if len(stack) < 2:
                raise ValueError("unbalanced ) at character %d" % pos)
            done = stack.pop()
            stack[-1].append(done)
        else:
            stack[-1].append(m.group(3) if m.group(3) is not None else m.group(4))
    if len(stack) != 1 or len(stack[0]) != 1:
        raise ValueError("unbalanced parentheses")
    return stack[0][0]


def _children(node, key):
    return [c for c in node[1:] if isinstance(c, list) and c and c[0] == key]


def _scale(*nodes):
    """Millimetres per coordinate step: the first (unit ...) or (resolution ...) found."""
    for node in nodes:
        for u in _children(node, "unit"):
            return _UNIT_MM[u[1]]
        for r in _children(node, "resolution"):
            return _UNIT_MM[r[1]] / float(r[2])
    raise ValueError("no (unit ...) or (resolution ...) for the placement")


def placement(text, session):
    """A Specctra file's placement: {reference: [(footprint, x_mm, y_mm, side, rotation), ...]}.

    A reference can have several entries (mounting holes often share
    one). An unplaced part has None for its place. A DSN gives
    coordinates in its placement's (unit ...) or (resolution ...), or else
    in the file's: (unit ...) first, then the resolution's steps. A
    session's placement gives them in the steps of the resolution it
    states. The footprint name drops KiCad's ::N suffix, which the session
    does not keep.
    """
    root = parse(text)
    sections = _children(root, "placement")
    if len(sections) != 1:
        raise ValueError("%d (placement ...) sections, not 1" % len(sections))
    section = sections[0]
    if session:
        if not _children(section, "resolution"):
            raise ValueError("the session's placement has no (resolution ...)")
        scale = _scale(section)
    else:
        scale = _scale(section, root)
    if scale <= 0:
        raise ValueError("a placement unit of zero")
    out = {}
    for comp in _children(section, "component"):
        footprint = re.sub(r"::\d+$", "", comp[1])
        for place in _children(comp, "place"):
            ref = place[1]
            if len(place) >= 6 and all(isinstance(v, str) for v in place[2:6]):
                entry = (footprint, float(place[2]) * scale, float(place[3]) * scale, place[4], float(place[5]) % 360.0)
            else:
                entry = (footprint, None, None, None, None)
            out.setdefault(ref, []).append(entry)
    return out


def _same(a, b):
    if a[0] != b[0] or a[3] != b[3]:
        return False
    if a[1] is None or b[1] is None:
        return a[1] is None and b[1] is None
    turn = abs(a[4] - b[4]) % 360.0
    return abs(a[1] - b[1]) <= _TOLERANCE_MM and abs(a[2] - b[2]) <= _TOLERANCE_MM and min(turn, 360.0 - turn) <= 0.01


def _describe(e):
    if e[1] is None:
        return "%s, unplaced" % e[0]
    # Specctra's y grows upwards, KiCad's downwards: print KiCad's.
    return "%s at (%.4f, %.4f) mm, %s, %g deg" % (e[0], e[1], -e[2], e[3], e[4])


def placement_changes(dsn, ses):
    """How the DSN's placement differs from the session's, one line each."""
    out = []
    for ref in sorted(set(dsn) | set(ses)):
        board = list(dsn.get(ref, []))
        theirs = list(ses.get(ref, []))
        for e in list(board):
            match = next((t for t in theirs if _same(e, t)), None)
            if match is not None:
                board.remove(e)
                theirs.remove(match)
        if not board and not theirs:
            continue
        if not theirs:
            out += ["%s is on the board (%s) but not in the session" % (ref, _describe(e)) for e in board]
        elif not board:
            out += ["%s is in the session (%s) but not on the board" % (ref, _describe(t)) for t in theirs]
        else:
            out.append("%s is %s; the session has %s" % (
                ref, " and ".join(_describe(e) for e in board), " and ".join(_describe(t) for t in theirs)))
    return out


def selftest():
    """Checks placement() and placement_changes(); exits non-zero on a failure."""
    dsn = """(pcb "b.dsn"
  (parser
    (string_quote ")
    (space_in_quoted_tokens on)
  )
  (resolution um 10)
  (unit um)
  (placement
    (component R_0603
      (place R1 115000.000000 -100000.000000 front 90.000000 (PN 1k))
    )
    (component R_0603::1
      (place "R 2" 103675.350000 -100000.000000 back 270.000000)
    )
    (component MountingHole
      (place H 100000 -100000 front 0)
      (place H 130000 -100000 front 0)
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
    (component MountingHole
      (place H 1300000 -1000000 front 0)
      (place H 1000000 -1000000 front 0)
    )
  )
  (routes (resolution mil 1) (library_out (padstack "Via (place X 1 2 front 0)")))
)"""
    d, s_ = placement(dsn, False), placement(ses, True)
    cases = [
        ("same placement: 0.05 um rounding, -90 = 270 deg, ::1, duplicates in another order", placement_changes(d, s_), []),
        ("the session's routes are not read", sorted(s_), ["H", "R 2", "R1"]),
        ("DSN in resolution steps", placement_changes(placement(
            dsn.replace("(unit um)", "").replace("115000.000000", "1150000").replace("103675.350000", "1036753.5")
            .replace("-100000.000000", "-1000000").replace("100000 -100000", "1000000 -1000000").replace("130000 -100000", "1300000 -1000000"),
            False), s_), []),
        ("placement's own unit wins", placement("(pcb x (unit um) (placement (unit mm) (component F (place U1 1 -2 front 0))))", False),
         {"U1": [("F", 1.0, -2.0, "front", 0.0)]}),
        ("mils, in steps of 1/1000 mil", placement("(pcb x (resolution mil 1000) (placement (component F (place U1 1000 -2000 front 0))))", False),
         {"U1": [("F", 0.0254, -0.0508, "front", 0.0)]}),
        ("0.1 um apart: the same", placement_changes(d, placement(ses.replace("1150000 -1000000", "1150001 -1000000"), True)), []),
        ("0.5 um apart: moved", len(placement_changes(d, placement(ses.replace("1150000 -1000000", "1150005 -1000000"), True))), 1),
        ("359.995 deg = 0 deg", placement_changes(
            placement("(pcb x (unit um) (placement (component F (place U1 0 0 front 359.995))))", False),
            placement("(session x (placement (resolution um 1) (component F (place U1 0 0 front 0))))", True)), []),
        ("R1 turned", len(placement_changes(d, placement(ses.replace("front 90", "front 0"), True))), 1),
        ("R 2 flipped", len(placement_changes(d, placement(ses.replace("back -90", "front -90"), True))), 1),
        ("R1 moved 10 mm, as printed", placement_changes(d, placement(ses.replace("1150000 -1000000", "1150000 -1100000"), True)),
         ["R1 is R_0603 at (115.0000, 100.0000) mm, front, 90 deg; the session has R_0603 at (115.0000, 110.0000) mm, front, 90 deg"]),
        ("the footprint of R1 and R 2 swapped at the same places", len(placement_changes(d, placement(
            ses.replace("(component R_0603", "(component R_0805"), True))), 2),
        ("one of two H moved", len(placement_changes(d, placement(ses.replace("(place H 1300000", "(place H 1310000"), True))), 1),
        ("one of two H gone", placement_changes(d, placement(ses.replace("(place H 1300000 -1000000 front 0)", ""), True)),
         ["H is on the board (MountingHole at (130.0000, 100.0000) mm, front, 0 deg) but not in the session"]),
        ("R 2 not in the session", len(placement_changes(d, placement(ses.replace('(place "R 2" 1036754 -1000000 back -90)', ""), True))), 1),
        ("an unplaced part", placement("(session x (placement (resolution um 1) (component F (place U1))))", True),
         {"U1": [("F", None, None, None, None)]}),
    ]
    failed = 0
    for name, got, want in cases:
        if isinstance(want, dict):
            ok = sorted(got) == sorted(want) and all(
                len(got[k]) == len(want[k]) and all(
                    all((abs(x - y) < 1e-9) if isinstance(x, float) else x == y for x, y in zip(g, w))
                    for g, w in zip(got[k], want[k])) for k in want)
        else:
            ok = got == want
        print("%s: %s" % ("ok" if ok else "FAIL", name))
        if not ok:
            print("  got  %r\n  want %r" % (got, want))
            failed += 1
    for name, text, is_ses in [
        ("a session without placement", "(session x (routes (resolution um 10)))", True),
        ("a session placement without resolution", "(session x (placement (component F (place U1 1 2 front 0))) (routes (resolution um 10)))", True),
        ("a DSN without unit or resolution", "(pcb x (placement (component F (place U1 1 2 front 0))))", False),
        ("an unknown unit", "(pcb x (unit furlong) (placement (component F (place U1 1 2 front 0))))", False),
        ("a zero resolution", "(session x (placement (resolution um 0) (component F (place U1 1 2 front 0))))", True),
        ("unbalanced parentheses", "(session x (placement (resolution um 10)", True),
    ]:
        try:
            placement(text, is_ses)
            print("FAIL: %s is accepted" % name)
            failed += 1
        except (ValueError, KeyError, ZeroDivisionError):
            print("ok: %s is refused" % name)
    if failed:
        sys.exit("ses: %d self-test case(s) failed" % failed)


def quote_nets(text):
    """The session with each bare net name, as in (net IN|SIDE, quoted."""
    return re.sub(r'\(net ([^\s"()]+)', lambda m: '(net "%s"' % m.group(1), text)


def report(board, name, left, router="Freerouting"):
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
    out.append("Routed by %s; %d connection(s) left unrouted." % (router, left))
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
        places = {}
        for path, is_ses in ((a.dsn, False), (a.ses, True)):
            try:
                with open(path, encoding="utf-8") as f:
                    places[is_ses] = placement(f.read(), is_ses)
            except (ValueError, KeyError, ZeroDivisionError, IndexError) as e:
                sys.exit("ses: cannot read the placement of %s: %s" % (path, e))
        board_places, ses_places = places[False], places[True]
        changes = placement_changes(board_places, ses_places)
        if changes:
            sys.exit(
                "ses: %s was routed for another placement:\n  %s\n"
                "Route the board again: bazel build %s --output_groups=reroute, "
                "then install -m 644 the new session (the .fresh.ses file) over %s." % (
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
