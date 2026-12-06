# SPDX-License-Identifier: Apache-2.0
"""fill --board BOARD --out OUT [--report REPORT]: BOARD with its zones
filled by KiCad's own zone filler, the one pcbnew's "Fill All Zones" runs.

KiCad's own Python runs it (the KiCad toolchain's `kicad_python`): the
filler is in its pcbnew module, and kicad-cli 9 has no command for it.
The board is loaded from its staged project, so the fill keeps the
project's clearances and its design rules (.kicad_dru). Rule areas
(keep-outs) are not filled; every other zone must come out filled, or
the action fails. The report lists each zone: its net, its layer, and
the area its fill covers.
"""

import argparse
import sys

import pcbnew


def area_mm2(zone):
    """The area of a zone's fill, on all its layers, in mm2."""
    total = 0.0
    for layer in zone.GetLayerSet().Seq():
        if zone.HasFilledPolysForLayer(layer):
            total += zone.GetFilledPolysList(layer).Area() / 1e12
    return total


def main(argv):
    p = argparse.ArgumentParser(prog="fill")
    p.add_argument("--board", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--report", required=True)
    a = p.parse_args(argv)

    board = pcbnew.LoadBoard(a.board)
    zones = [z for z in board.Zones() if not z.GetIsRuleArea()]
    if not zones:
        sys.exit("fill: %s has no zone to fill (rule areas are not filled)" % a.board)
    filler = pcbnew.ZONE_FILLER(board)
    if not filler.Fill(board.Zones()):
        sys.exit("fill: KiCad could not fill the zones of %s" % a.board)
    rows, empty = [], []
    for z in zones:
        name = z.GetZoneName() or "(no name)"
        layers = ", ".join(board.GetLayerName(layer) for layer in z.GetLayerSet().Seq())
        area = area_mm2(z)
        if not z.IsFilled() or area <= 0:
            empty.append("%s on %s (%s)" % (z.GetNetname(), layers, name))
        rows.append((z.GetNetname(), layers, name, area))
    if empty:
        sys.exit("fill: these zones came out empty: %s" % "; ".join(empty))
    if not pcbnew.SaveBoard(a.out, board):
        sys.exit("fill: KiCad could not write %s" % a.out)
    with open(a.report, "w", encoding="utf-8", newline="\n") as f:
        f.write("# Zones filled\n\n| Net | Layers | Zone | Filled (mm2) |\n|---|---|---|---:|\n")
        for net, layers, name, area in sorted(rows):
            f.write("| %s | %s | %s | %.2f |\n" % (net, layers, name, area))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
