# SPDX-License-Identifier: Apache-2.0
"""kicad_fill_zones: a board's zones, filled by KiCad's own zone filler."""

load(":design.bzl", "KicadPcbInfo")
load(":run_tool.bzl", "RUN_TOOL_TOOLCHAINS", "run_tool")

_KICAD = Label("//kicad:toolchain_type")

def _kicad_fill_zones_impl(ctx):
    pcb = ctx.attr.pcb[KicadPcbInfo]
    base = ctx.label.name[:-len(".kicad_pcb")] if ctx.label.name.endswith(".kicad_pcb") else ctx.label.name
    out = ctx.actions.declare_file(base + ".kicad_pcb")
    report = ctx.actions.declare_file(base + ".fill.md")

    # -I -B: the script sees no PYTHON* variable, user site or current
    # directory, and writes no .pyc files into the external toolchain tree.
    run_tool(
        ctx,
        _KICAD,
        "kicad_python",
        arguments = ["-I", "-B", ctx.file._fill.path, "--board", pcb.board.path, "--out", out.path, "--report", report.path],
        inputs = depset([ctx.file._fill], transitive = [pcb.files]),
        outputs = [out, report],
        mnemonic = "KicadFillZones",
        progress_message = "Filling the zones of %{label}",
    )
    return [
        DefaultInfo(files = depset([out])),
        OutputGroupInfo(report = depset([report])),
    ]

def _fill_selftest_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    run_tool(
        ctx,
        _KICAD,
        "kicad_python",
        arguments = ["-I", "-B", ctx.file._fill.path, "--selftest"],
        inputs = [ctx.file._fill],
        stdout = out,
        mnemonic = "KicadFillSelftest",
        progress_message = "Checking kicad_fill_zones's filler",
    )
    return [DefaultInfo(files = depset([out]))]

fill_selftest = rule(
    implementation = _fill_selftest_impl,
    doc = "Runs fill.py's self-test in KiCad's Python: boards built in memory, filled or refused as they should be.",
    attrs = {
        "_fill": attr.label(
            default = "//kicad/private/fill:fill.py",
            allow_single_file = True,
        ),
    },
    toolchains = [_KICAD] + RUN_TOOL_TOOLCHAINS,
)

kicad_fill_zones = rule(
    implementation = _kicad_fill_zones_impl,
    doc = """A board with its zones filled by KiCad's own zone filler.

A zone (a copper pour, such as a GND plane) is only an outline until it
is filled; KiCad fills it in pcbnew, and kicad-cli has no command for it.
This rule runs the same filler, in the KiCad toolchain's own Python
(`kicad_python`), so a board built by rules, such as one routed by
`kicad_autoroute`, gets its pours as copper.

```starlark
kicad_autoroute(
    name = "routed",
    allow_unrouted = True,           # GND is left to its zone
    pcb = ":placed",                 # with a GND zone, unfilled
)

kicad_pcb(
    name = "routed_pcb",
    board = ":routed",
    design_rules = ":jlcpcb_rules",
    netlist = ":netlist",
)

kicad_fill_zones(
    name = "filled",                 # filled.kicad_pcb
    pcb = ":routed_pcb",
)

kicad_pcb(
    name = "pcb",
    board = ":filled",
    design_rules = ":jlcpcb_rules",
    netlist = ":netlist",
)
```

Freerouting treats a net with a zone as a plane and leaves its
connections to it, so they are unrouted until the zone is filled: route
with `allow_unrouted = True`, and let the DRC of the filled board (which
fails on unconnected items) check that the pour connects every pad.

The fill keeps the board's clearances, from its project and its design
rules (`kicad_pcb`'s `design_rules`). Rule areas (keep-outs) are not
filled, and copper pours keep out of them. Every other zone must come
out filled, or the build fails; a board with no zone to fill fails too.
Zones inside footprints are filled too, as pcbnew's "Fill All Zones"
fills them. The output group `report` is `<name>.fill.md`: for each zone
and layer, its net, name and filled area in mm².

`allow_unrouted = True` lets every net stay unrouted, not only a zone's.
So check the filled board with `kicad_drc_test` before anything is made
from it, such as Gerbers: it fails on any unconnected item.""",
    attrs = {
        "pcb": attr.label(
            doc = "The board whose zones to fill (`kicad_pcb`).",
            mandatory = True,
            providers = [KicadPcbInfo],
        ),
        "_fill": attr.label(
            default = "//kicad/private/fill:fill.py",
            allow_single_file = True,
        ),
    },
    toolchains = [_KICAD] + RUN_TOOL_TOOLCHAINS,
)
