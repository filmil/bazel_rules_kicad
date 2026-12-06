# SPDX-License-Identifier: Apache-2.0
"""fill --board BOARD --out OUT --report REPORT: BOARD with its zones
filled by KiCad's own zone filler, the one pcbnew's "Fill All Zones" runs.
fill --selftest: the checks below, on boards built in memory.

KiCad's own Python runs it (the KiCad toolchain's `kicad_python`): the
filler is in its pcbnew module, and kicad-cli 9 has no command for it.
The board is loaded from its staged project, so the fill keeps the
project's clearances and its design rules (.kicad_dru). The board's
zones and its footprints' are filled, as "Fill All Zones" fills them.
Rule areas (keep-outs) are not filled. Every other zone must come out
with copper on each of its layers, or the action fails. The report lists
each zone and layer: its net, its name and the area of copper there.
"""

import argparse
import os
import sys
import tempfile

import pcbnew


class FillError(Exception):
    """A board whose zones cannot be filled as asked."""


def all_zones(board):
    """The board's zones and its footprints', as pcbnew fills them all."""
    zones = list(board.Zones())
    for fp in board.GetFootprints():
        zones += list(fp.Zones())
    return zones


def cell(text):
    """Text for a Markdown table cell: no pipe or line break."""
    return " ".join(text.replace("|", "\\|").split())


def fill_board(board):
    """Fills board's zones in place. Returns the report's rows, one per
    copper zone and layer: (net, layer, zone name, area in mm2)."""
    zones = all_zones(board)
    copper = [z for z in zones if not z.GetIsRuleArea()]
    if not copper:
        raise FillError("no zone to fill (rule areas are not filled)")
    if not pcbnew.ZONE_FILLER(board).Fill(zones):
        raise FillError("KiCad could not fill the zones")
    rows, empty = [], []
    for z in copper:
        net = z.GetNetname() or "(no net)"
        name = z.GetZoneName() or "(no name)"
        for layer in z.GetLayerSet().Seq():
            lname = board.GetLayerName(layer)
            area = 0.0
            if z.HasFilledPolysForLayer(layer):
                area = z.GetFilledPolysList(layer).Area() / 1e12
            if area <= 0:
                empty.append("%s on %s (%s)" % (net, lname, name))
            rows.append((net, lname, name, area))
    if empty:
        raise FillError("these zones came out empty: %s" % "; ".join(empty))
    return sorted(rows)


def report(rows):
    out = ["# Zones filled\n\n| Net | Layer | Zone | Filled (mm2) |\n|---|---|---|---:|\n"]
    for net, layer, name, area in rows:
        out.append("| %s | %s | %s | %.2f |\n" % (cell(net), cell(layer), cell(name), area))
    return "".join(out)


def _board(w=20, h=10):
    """A board w by h mm, outline only."""
    board = pcbnew.BOARD()
    edge = pcbnew.PCB_SHAPE(board)
    edge.SetShape(pcbnew.SHAPE_T_RECT)
    edge.SetLayer(pcbnew.Edge_Cuts)
    edge.SetStart(pcbnew.VECTOR2I(0, 0))
    edge.SetEnd(pcbnew.VECTOR2I(pcbnew.FromMM(w), pcbnew.FromMM(h)))
    board.Add(edge)
    return board


def _zone(board, layers, pts, name, rule_area=False):
    zone = pcbnew.ZONE(board)
    ls = pcbnew.LSET()
    for layer in layers:
        ls.AddLayer(layer)
    zone.SetLayerSet(ls)
    zone.SetZoneName(name)
    outline = zone.Outline()
    outline.NewOutline()
    for x, y in pts:
        outline.Append(pcbnew.FromMM(x), pcbnew.FromMM(y))
    if rule_area:
        zone.SetIsRuleArea(True)
        zone.SetDoNotAllowCopperPour(True)
    board.Add(zone)
    return zone


def _reload(board):
    """board, saved and loaded again: pcbnew fills only a board loaded
    from a file (one built in memory has no project, and the filler
    crashes on it)."""
    with tempfile.TemporaryDirectory() as d:
        path = os.path.join(d, "selftest.kicad_pcb")
        if not pcbnew.SaveBoard(path, board):
            sys.exit("selftest: could not write %s" % path)
        return pcbnew.LoadBoard(path)


def _rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def selftest():
    F, B = pcbnew.F_Cu, pcbnew.B_Cu
    bad = 0

    def expect(what, board, want):
        nonlocal bad
        try:
            got = fill_board(_reload(board))
        except FillError as e:
            got = "error: %s" % e
        ok = (want(got) if callable(want) else want in str(got))
        if not ok:
            bad += 1
            print("selftest: %s: got %r" % (what, got))

    expect("no zone", _board(), "error: no zone to fill")
    b = _board()
    _zone(b, [B], _rect(1, 1, 19, 9), "keep", rule_area=True)
    expect("rule area only", b, "error: no zone to fill")
    b = _board()
    _zone(b, [B], _rect(30, 30, 40, 40), "outside")
    expect("zone off the board", b, "error: these zones came out empty")
    # Two layers, one kept clear by a rule area: that layer is empty.
    b = _board()
    _zone(b, [F, B], _rect(1, 1, 19, 9), "both")
    _zone(b, [F], _rect(0, 0, 20, 10), "clear F", rule_area=True)
    expect("one layer empty", b, "on F.Cu (both)")
    # A rule area inside a pour: the pour fills around it; one row per layer.
    b = _board()
    _zone(b, [F, B], _rect(1, 1, 19, 9), "pour")
    _zone(b, [B], _rect(5, 3, 9, 7), "hole", rule_area=True)
    expect("pour around a keep-out", b,
           lambda rows: isinstance(rows, list) and len(rows) == 2
           and rows[0][1] == "B.Cu" and rows[1][1] == "F.Cu" and rows[0][3] < rows[1][3])
    if cell("a|b\nc") != "a\\|b c":
        bad += 1
        print("selftest: cell: got %r" % cell("a|b\nc"))
    if bad:
        sys.exit("selftest: %d case(s) failed" % bad)
    print("selftest: 6 cases pass")


def main(argv):
    if argv == ["--selftest"]:
        selftest()
        return 0
    p = argparse.ArgumentParser(prog="fill")
    p.add_argument("--board", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--report", required=True)
    a = p.parse_args(argv)
    board = pcbnew.LoadBoard(a.board)
    try:
        rows = fill_board(board)
    except FillError as e:
        sys.exit("fill: %s: %s" % (a.board, e))
    if not pcbnew.SaveBoard(a.out, board):
        sys.exit("fill: KiCad could not write %s" % a.out)
    with open(a.report, "w", encoding="utf-8", newline="\n") as f:
        f.write(report(rows))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
