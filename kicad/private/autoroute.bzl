# SPDX-License-Identifier: Apache-2.0
"""kicad_autoroute: a board's copper, routed by Freerouting."""

load(":design.bzl", "KicadPcbInfo")
load(":run_tool.bzl", "RUN_TOOL_TOOLCHAINS", "run_tool")

_KICAD = Label("//kicad:toolchain_type")
_FREEROUTING = Label("//kicad:freerouting_toolchain_type")

def _kicad_autoroute_impl(ctx):
    pcb = ctx.attr.pcb[KicadPcbInfo]
    base = ctx.label.name[:-len(".kicad_pcb")] if ctx.label.name.endswith(".kicad_pcb") else ctx.label.name
    dsn = ctx.actions.declare_file(base + ".dsn")

    own = (ctx.label.package + "/" if ctx.label.package else "") + base + ".fresh.ses"
    if ctx.file.ses and ctx.file.ses.short_path == own:
        fail("%s: ses is %s, this target's own reroute output; rename it, for example to %s.ses" % (ctx.label, own, base))

    # With a committed session, Freerouting's own goes to the output group
    # reroute only, and Bazel runs Freerouting only when it is asked for.
    fresh = ctx.actions.declare_file(base + (".fresh.ses" if ctx.file.ses else ".ses"))
    ses = ctx.file.ses or fresh
    out = ctx.actions.declare_file(base + ".kicad_pcb")
    report = ctx.actions.declare_file(base + ".routing.md")

    # 1. The board as Specctra DSN, with the vendor's clearance.
    if ctx.attr.max_passes < 0:
        fail("%s: max_passes must be 0 (Freerouting's default) or more, not %d" % (ctx.label, ctx.attr.max_passes))

    # -I -B: the scripts see no PYTHON* variable, user site or current
    # directory, and do not write .pyc files into the external toolchain tree.
    args = ["-I", "-B", ctx.file._dsn.path, "--board", pcb.board.path, "--out", dsn.path]
    inputs = [ctx.file._dsn]
    if pcb.design_rules:
        args += ["--rules", pcb.design_rules.path]
    run_tool(
        ctx,
        _KICAD,
        "kicad_python",
        arguments = args,
        inputs = depset(inputs, transitive = [pcb.files]),
        outputs = [dsn],
        mnemonic = "KicadDsn",
        progress_message = "Exporting %{label} for Freerouting",
    )

    # 2. Freerouting, headless, on one thread, with no telemetry, no
    # analytics, no log file, console messages from warnings up, and no
    # network. Its settings go to the
    # XDG directories, which run_tool points inside the action.
    fr = ctx.toolchains[_FREEROUTING].freerouting
    fargs = [
        "-Djava.awt.headless=true",
        "-jar",
        fr.jar.path,
        "--gui.enabled=false",
        "--profile.allow_telemetry=false",
        "--usage_and_diagnostic_data.disable_analytics=true",
        "--logging.file.enabled=false",
        "--logging.console.level=WARN",
        "-de",
        dsn.path,
        "-do",
        fresh.path,
        "-mt",
        "1",
    ]
    if ctx.attr.max_passes:
        fargs += ["-mp", str(ctx.attr.max_passes)]
    run_tool(
        ctx,
        _FREEROUTING,
        "java",
        arguments = fargs,
        inputs = [dsn],
        outputs = [fresh],
        mnemonic = "Freerouting",
        progress_message = "Routing %{label} with Freerouting",
        block_network = True,
    )

    # 3. The routes, back into the board.
    sargs = ["-I", "-B", ctx.file._ses.path, "--board", pcb.board.path, "--ses", ses.path, "--out", out.path, "--report", report.path]
    if ctx.attr.allow_unrouted:
        sargs.append("--allow_unrouted")
    sinputs = [ctx.file._ses, ses]
    if ctx.file.ses:
        # The label as a user types it: //pkg:name in the main repository.
        label = str(ctx.label) if ctx.label.repo_name else "//%s:%s" % (ctx.label.package, ctx.label.name)
        sargs += ["--dsn", dsn.path, "--label", label]
        sinputs.append(dsn)
    run_tool(
        ctx,
        _KICAD,
        "kicad_python",
        arguments = sargs,
        inputs = depset(sinputs, transitive = [pcb.files]),
        outputs = [out, report],
        mnemonic = "KicadSes",
        progress_message = "Importing the routes of %{label}",
    )
    return [
        DefaultInfo(files = depset([out])),
        OutputGroupInfo(dsn = depset([dsn]), ses = depset([ses]), reroute = depset([fresh]), report = depset([report])),
    ]

kicad_autoroute = rule(
    implementation = _kicad_autoroute_impl,
    doc = """A board's copper, routed by Freerouting.

```starlark
kicad_pcb(
    name = "placed",
    board = "placed.kicad_pcb",     # footprints placed, nets assigned, no copper
    design_rules = ":jlcpcb_rules",  # hdlf_rules_fab's fab_rules, or a .kicad_dru
    netlist = ":netlist",
)

kicad_autoroute(
    name = "routed",
    pcb = ":placed",
)

kicad_pcb(
    name = "pcb",
    board = ":routed",              # routed.kicad_pcb
    design_rules = ":jlcpcb_rules",
    netlist = ":netlist",
)

kicad_drc_test(
    name = "drc_test",
    pcb = ":pcb",
)
```

The output is `<name>.kicad_pcb`: the board of `pcb` with Freerouting's
tracks and vias. Three actions make it:

1. KiCad's own Python exports the board as Specctra DSN (`<name>.dsn`).
   When `pcb` has design rules, every net class's clearance becomes at
   least the largest `clearance` or `edge_clearance` minimum in them, and
   its track width at least the largest `track_width` minimum, because
   Freerouting keeps one clearance. Hole clearances stay the DRC's to
   check.
2. Freerouting routes it (`<name>.ses`), headless and on one thread, with
   its telemetry, analytics and log file off, in an action without
   network where the strategy allows.
3. KiCad's Python imports the session into the board. New tracks and vias
   get UUIDs from a seeded generator, so the same inputs give the same
   board. A connection left unrouted fails the build, unless
   `allow_unrouted`. It also writes the report below.

Freerouting's result is not checked against the design rules: give the
routed board to `kicad_drc_test`, and to `kicad_render` for its images.

## A committed route

Freerouting is not always reproducible: it has routed a board two ways
from byte-identical inputs, for a reason not yet known. For a board that
must come out the same on every build, route it once and commit the
session:

```starlark
kicad_autoroute(
    name = "routed",
    pcb = ":placed",
    ses = "routed.ses",             # Freerouting's session, committed
)
```

With `ses`, the build imports that session and does not run Freerouting.
The import first checks that the session was routed for the board's
current placement, every component with the same footprint at the same
place, side and rotation, and fails if not, naming the parts that moved.
To route again, after the placement changes or to take a new route:

```sh
bazel build //pkg:routed --output_groups=reroute
install -m 644 bazel-bin/pkg/routed.fresh.ses pkg/routed.ses
```

(Bazel's outputs are read-only; `install -m 644` writes a normal file.)

The first session comes the same way from a target without `ses`
(`bazel build //pkg:routed --output_groups=ses`, file `routed.ses`). The
check covers placement only: a changed netlist or design rule leaves
the session in place, and `kicad_drc_test` and the unrouted count are
what find a route that no longer fits.

The output group `report` holds `<name>.routing.md`, the routing for a
person to read: per net, the track length on each copper layer, the
tracks and the vias, and how many connections are left unrouted. The
output groups `dsn` and `ses` hold the DSN and the session imported, and
`reroute` Freerouting's session of this build: with `ses`, a new
`<name>.fresh.ses`, routed only when that group is built.
""",
    attrs = {
        "pcb": attr.label(
            doc = "The board to route (`kicad_pcb`): its footprints placed and their pads on nets. " +
                  "Copper it has already stays, and Freerouting routes around it.",
            mandatory = True,
            providers = [KicadPcbInfo],
        ),
        "max_passes": attr.int(
            doc = "Freerouting's most routing passes; 0 keeps Freerouting's own default.",
            default = 0,
        ),
        "allow_unrouted": attr.bool(
            doc = "Write the board even when connections are left unrouted.",
            default = False,
        ),
        "ses": attr.label(
            doc = "A committed Freerouting session (`.ses`) to import instead of routing. " +
                  "It must have been routed for the board's current placement. See \"A committed route\".",
            allow_single_file = [".ses"],
        ),
        "_dsn": attr.label(
            default = "//kicad/private/autoroute:dsn.py",
            allow_single_file = True,
        ),
        "_ses": attr.label(
            default = "//kicad/private/autoroute:ses.py",
            allow_single_file = True,
        ),
    },
    toolchains = [_KICAD, _FREEROUTING] + RUN_TOOL_TOOLCHAINS,
)

def _autoroute_selftest_impl(ctx):
    out = ctx.actions.declare_file(ctx.label.name + ".txt")
    run_tool(
        ctx,
        _KICAD,
        "kicad_python",
        arguments = ["-I", "-B", ctx.file.script.path, "--selftest"],
        inputs = [ctx.file.script],
        stdout = out,
        mnemonic = "KicadAutorouteSelftest",
        progress_message = "Running the self-test of %s" % ctx.file.script.basename,
    )
    return [DefaultInfo(files = depset([out]))]

autoroute_selftest = rule(
    implementation = _autoroute_selftest_impl,
    doc = "Runs the self-test of dsn.py (its design rules reader) or ses.py (its placement check); it builds only if the test passes.",
    attrs = {
        "script": attr.label(
            default = "//kicad/private/autoroute:dsn.py",
            allow_single_file = True,
        ),
    },
    toolchains = [_KICAD] + RUN_TOOL_TOOLCHAINS,
)
