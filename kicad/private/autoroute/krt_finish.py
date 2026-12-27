# SPDX-License-Identifier: Apache-2.0
"""Finishes a board routed by KiCadRoutingTools (kicad_autoroute with
router = "krt"):

    python3 krt_finish.py --routed R.kicad_pcb --out O.kicad_pcb \\
        --report O.md [--allow_unrouted]

KiCad's own Python runs it. It counts the connections left unrouted, writes
the same report as Freerouting's import (ses.py), and copies the routed
board to --out byte for byte. Unless --allow_unrouted, a connection left
unrouted fails.
"""

import argparse
import os
import shutil
import sys

import pcbnew

# The action runs python -I, which leaves this script's directory off
# sys.path; ses.py, its neighbour, has the report.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ses  # noqa: E402


def main(argv):
    p = argparse.ArgumentParser(prog="krt_finish")
    p.add_argument("--routed", required=True)
    p.add_argument("--out", required=True)
    p.add_argument("--report", required=True)
    p.add_argument("--allow_unrouted", action="store_true")
    a = p.parse_args(argv)
    board = pcbnew.LoadBoard(a.routed)
    board.BuildConnectivity()
    left = board.GetConnectivity().GetUnconnectedCount(False)
    with open(a.report, "w", encoding="utf-8") as f:
        f.write(ses.report(board, os.path.basename(a.out), left, router="KiCadRoutingTools"))
    if left and not a.allow_unrouted:
        sys.exit("krt_finish: KiCadRoutingTools left %d connection(s) unrouted" % left)
    shutil.copyfile(a.routed, a.out)


if __name__ == "__main__":
    main(sys.argv[1:])
