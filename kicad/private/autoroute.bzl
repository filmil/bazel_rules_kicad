# SPDX-License-Identifier: Apache-2.0
"""kicad_autoroute: a board's copper, routed by Freerouting or KiCadRoutingTools."""

load(":design.bzl", "KicadPcbInfo")
load(":run_tool.bzl", "RUN_TOOL_TOOLCHAINS", "run_tool")

_KICAD = Label("//kicad:toolchain_type")
_FREEROUTING = Label("//kicad:freerouting_toolchain_type")
_KRT = Label("//kicad:krt_toolchain_type")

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

_freerouting_autoroute = rule(
    implementation = _kicad_autoroute_impl,
    doc = "kicad_autoroute with router = \"freerouting\": see kicad_autoroute.",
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

def _krt_autoroute_impl(ctx):
    pcb = ctx.attr.pcb[KicadPcbInfo]
    kicad = ctx.toolchains[_KICAD]
    krt = ctx.toolchains[_KRT].krt
    if "kicad_python" not in kicad.tools:
        fail("%s: the KiCad toolchain has no kicad_python; router = \"krt\" needs it, for KiCadRoutingTools' exact fill and for the unrouted count" % ctx.label)
    base = ctx.label.name[:-len(".kicad_pcb")] if ctx.label.name.endswith(".kicad_pcb") else ctx.label.name
    routed = ctx.actions.declare_file(base + ".krt.kicad_pcb")
    out = ctx.actions.declare_file(base + ".kicad_pcb")
    report = ctx.actions.declare_file(base + ".routing.md")
    cli, kpy = kicad.tools["kicad_cli"], kicad.tools["kicad_python"]

    # 1. route.py, with KiCad's kicad-cli and Python from the toolchain and
    # no network. The same order of sets and dicts on every run, no .pyc
    # written into the release's files, and one thread each for numpy's
    # and scipy's OpenBLAS: the same result whatever the machine's cores.
    env = dict(getattr(kicad, "env", {}) or {})
    env.update({
        "PYTHONHASHSEED": "0",
        "PYTHONDONTWRITEBYTECODE": "1",
        "OPENBLAS_NUM_THREADS": "1",
        "OMP_NUM_THREADS": "1",
    })
    path_env = dict(getattr(kicad, "path_env", {}) or {})
    path_env["KICAD_CLI"] = cli.executable
    path_env["KICAD_PYTHON"] = kpy.executable
    run_tool(
        ctx,
        _KRT,
        "route",
        # -B: no .pyc written; -s: no user site directory; -P: not the
        # script's own directory first on sys.path. No -E: the action's
        # environment is only what this rule sets (PYTHONHASHSEED among
        # it). krt_route.py puts the wheels' directories on sys.path.
        arguments = ["-B", "-s", "-P", krt.script.path] +
                    [a for p in krt.pythonpath for a in ("--pythonpath", p)] +
                    ["--krt_root", krt.root, "--", pcb.board.path, routed.path] + ctx.attr.krt_args,
        inputs = depset(transitive = [pcb.files, kicad.tool_inputs]),
        outputs = [routed],
        tools = [cli, kpy],
        env = env,
        path_env = path_env,
        home_env = list(getattr(kicad, "home_env", []) or []),
        block_network = True,
        mnemonic = "KrtRoute",
        progress_message = "Routing %{label} with KiCadRoutingTools",
    )

    # 2. The unrouted count and the report; the board itself is copied.
    args = ["-I", "-B", ctx.file._finish.path, "--routed", routed.path, "--out", out.path, "--report", report.path]
    if ctx.attr.allow_unrouted:
        args.append("--allow_unrouted")
    run_tool(
        ctx,
        _KICAD,
        "kicad_python",
        arguments = args,
        inputs = [ctx.file._finish, ctx.file._ses, routed],
        outputs = [out, report],
        mnemonic = "KrtFinish",
        progress_message = "Checking the routes of %{label}",
    )
    return [
        DefaultInfo(files = depset([out])),
        OutputGroupInfo(report = depset([report])),
    ]

_krt_autoroute = rule(
    implementation = _krt_autoroute_impl,
    doc = "kicad_autoroute with router = \"krt\": see kicad_autoroute.",
    attrs = {
        "pcb": attr.label(mandatory = True, providers = [KicadPcbInfo]),
        "allow_unrouted": attr.bool(default = False),
        "krt_args": attr.string_list(),
        "_finish": attr.label(
            default = "//kicad/private/autoroute:krt_finish.py",
            allow_single_file = True,
        ),
        "_ses": attr.label(
            default = "//kicad/private/autoroute:ses.py",
            allow_single_file = True,
        ),
    },
    toolchains = [_KICAD, _KRT] + RUN_TOOL_TOOLCHAINS,
)

_ROUTERS = ("freerouting", "krt")

def kicad_autoroute(
        name,
        pcb,
        router = "freerouting",
        allow_unrouted = False,
        max_passes = None,
        ses = None,
        krt_args = None,
        **kwargs):
    """A board's copper, routed by Freerouting or by KiCadRoutingTools.

    Freerouting is the default; `router = "krt"` picks KiCadRoutingTools.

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

    With Freerouting, the output is `<name>.kicad_pcb`: the board of `pcb`
    with Freerouting's tracks and vias. Three actions make it:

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

    ## KiCadRoutingTools

    ```starlark
    kicad_autoroute(
        name = "routed",
        pcb = ":placed",
        router = "krt",
    )
    ```

    With `router = "krt"`, KiCadRoutingTools routes the board
    (https://github.com/drandyhaas/KiCadRoutingTools, MIT). It works on the
    `.kicad_pcb` itself, with no DSN, and reads the board's design rules,
    conditional rules included, from the staged `.kicad_dru`, through the
    pinned kicad-cli. Two actions make `<name>.kicad_pcb`:

    1. KiCadRoutingTools' `route.py` routes the board, on rules_python's
       Python 3.14 with pinned numpy, scipy and shapely wheels, in an action
       without network. `krt_args` passes it more options, such as
       `["--escalation", "board"]`, which narrows a failing net's tracks only
       down to the board's own minimums, not the fab's floor.
    2. KiCad's Python counts the connections left unrouted and writes the
       report below. A connection left unrouted fails the build, unless
       `allow_unrouted`.

    The same inputs give the same board: new items get UUIDs from a
    generator seeded with the board, and Python's hashing and the numerical
    libraries' threads are fixed. So a committed route is not needed, and
    `ses` and `max_passes`, which are Freerouting's, are errors with
    `router = "krt"`.

    KiCadRoutingTools, Python 3.14 and the wheels are fetched only for a
    target with `router = "krt"`. Under Bazel 8, rules_python's rules ask for
    a C++ toolchain though they compile nothing; register one (such as
    hermetic_cc_toolchain's) to use `router = "krt"` there. Bazel 9 does not
    ask. Linux x86_64 only, as KiCad here.

    ## Outputs

    The output group `report` holds `<name>.routing.md`, the routing for a
    person to read: per net, the track length on each copper layer, the
    tracks and the vias, and how many connections are left unrouted. With
    Freerouting, the output groups `dsn` and `ses` hold the DSN and the
    session imported, and `reroute` Freerouting's session of this build:
    with `ses`, a new `<name>.fresh.ses`, routed only when that group is
    built.

    Args:
        name: The target's name; the output is `<name>.kicad_pcb`.
        pcb: The board to route (`kicad_pcb`): its footprints placed and
            their pads on nets. Copper it has already stays, and the
            router routes around it.
        router: `"freerouting"` (the default) or `"krt"`, KiCadRoutingTools.
        allow_unrouted: Write the board even when connections are left
            unrouted.
        max_passes: Freerouting only: its most routing passes; 0 or unset
            keeps Freerouting's own default.
        ses: Freerouting only: a committed Freerouting session (`.ses`) to
            import instead of routing. It must have been routed for the
            board's current placement. See "A committed route".
        krt_args: KiCadRoutingTools only: more options for its `route.py`.
        **kwargs: The attributes every rule has, such as `tags` and
            `visibility`.
    """
    if router not in _ROUTERS:
        fail("kicad_autoroute %s: router is %r; it must be one of %s" % (name, router, ", ".join(_ROUTERS)))
    if router == "freerouting":
        if krt_args != None:
            fail("kicad_autoroute %s: krt_args is for router = \"krt\" only" % name)
        _freerouting_autoroute(
            name = name,
            pcb = pcb,
            allow_unrouted = allow_unrouted,
            max_passes = max_passes or 0,
            ses = ses,
            **kwargs
        )
        return
    for attr_name, value in (("ses", ses), ("max_passes", max_passes)):
        if value != None:
            fail("kicad_autoroute %s: %s is Freerouting's; leave it out with router = \"krt\"" % (name, attr_name))
    _krt_autoroute(
        name = name,
        pcb = pcb,
        allow_unrouted = allow_unrouted,
        krt_args = krt_args or [],
        **kwargs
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
