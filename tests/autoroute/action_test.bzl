# SPDX-License-Identifier: Apache-2.0
"""Analysis tests: kicad_autoroute's actions and their options, with Freerouting
and with KiCadRoutingTools (router = "krt")."""

load("@bazel_skylib//lib:unittest.bzl", "analysistest", "asserts")

def _actions(env):
    by = {}
    for a in analysistest.target_actions(env):
        by.setdefault(a.mnemonic, []).append(a)
    for m in ["KicadDsn", "Freerouting", "KicadSes"]:
        asserts.equals(env, 1, len(by.get(m, [])), "%s actions" % m)
    return by

def _tool_args(action):
    argv = action.argv
    return argv[argv.index("--") + 2:]

def _autoroute_action_impl(ctx):
    env = analysistest.begin(ctx)
    by = _actions(env)
    dsn = _tool_args(by["KicadDsn"][0])
    asserts.equals(env, "-I", dsn[0], "isolated Python")
    asserts.equals(env, "-B", dsn[1], "no bytecode writes into toolchain")
    asserts.true(env, dsn[2].endswith("/autoroute/dsn.py"), "the export script: %s" % dsn[2])
    asserts.true(env, "--rules" in dsn, "the design rules go to the export")
    if "--rules" in dsn:
        asserts.true(env, dsn[dsn.index("--rules") + 1].endswith("placed_project/board.kicad_dru"), "the staged rules")

    fr = by["Freerouting"][0]
    args = _tool_args(fr)
    for flag in [
        "-Djava.awt.headless=true",
        "--gui.enabled=false",
        "--profile.allow_telemetry=false",
        "--usage_and_diagnostic_data.disable_analytics=true",
        "--logging.file.enabled=false",
    ]:
        asserts.true(env, flag in args, "Freerouting gets %s" % flag)
    asserts.true(env, "-mt" in args and args[args.index("-mt") + 1] == "1", "one thread")
    asserts.false(env, "-mp" in args, "-mp only when asked for")
    asserts.true(env, args[args.index("-jar") + 1].endswith("freerouting.jar"), "the jar")

    ses = _tool_args(by["KicadSes"][0])
    asserts.equals(env, "-I", ses[0], "isolated Python")
    asserts.equals(env, "-B", ses[1], "no bytecode writes into toolchain")
    asserts.true(env, ses[2].endswith("/autoroute/ses.py"), "the import script: %s" % ses[2])
    asserts.false(env, "--allow_unrouted" in ses, "unrouted fails by default")
    files = [f.basename for f in analysistest.target_under_test(env)[DefaultInfo].files.to_list()]
    asserts.equals(env, ["routed.kicad_pcb"], files)
    return analysistest.end(env)

autoroute_action_test = analysistest.make(_autoroute_action_impl)

def _autoroute_options_action_impl(ctx):
    env = analysistest.begin(ctx)
    by = _actions(env)
    args = _tool_args(by["Freerouting"][0])
    asserts.true(env, "-mp" in args and args[args.index("-mp") + 1] == "7", "-mp 7")
    asserts.true(env, "--allow_unrouted" in _tool_args(by["KicadSes"][0]), "--allow_unrouted")
    return analysistest.end(env)

autoroute_options_action_test = analysistest.make(_autoroute_options_action_impl)

def _autoroute_no_rules_action_impl(ctx):
    env = analysistest.begin(ctx)
    by = _actions(env)
    asserts.false(env, "--rules" in _tool_args(by["KicadDsn"][0]), "no --rules without design rules")
    return analysistest.end(env)

autoroute_no_rules_action_test = analysistest.make(_autoroute_no_rules_action_impl)

def _autoroute_ses_action_impl(ctx):
    env = analysistest.begin(ctx)
    by = _actions(env)
    fresh = by["Freerouting"][0].outputs.to_list()
    asserts.equals(env, ["committed.fresh.ses"], [f.basename for f in fresh], "Freerouting's own session")
    imp = by["KicadSes"][0]
    args = _tool_args(imp)
    committed = args[args.index("--ses") + 1]
    asserts.true(env, committed.endswith("tests/autoroute/routed.ses"), "the committed session is imported: %s" % committed)
    asserts.false(env, fresh[0] in imp.inputs.to_list(), "the import does not wait for Freerouting")
    asserts.true(env, "--dsn" in args, "the placement is checked against the DSN")
    asserts.equals(env, "//tests/autoroute:committed", args[args.index("--label") + 1], "the message names the target as a user types it")
    files = [f.basename for f in analysistest.target_under_test(env)[DefaultInfo].files.to_list()]
    asserts.equals(env, ["committed.kicad_pcb"], files)
    groups = analysistest.target_under_test(env)[OutputGroupInfo]
    asserts.equals(env, ["routed.ses"], [f.basename for f in groups.ses.to_list()], "ses: the session imported")
    asserts.equals(env, ["committed.fresh.ses"], [f.basename for f in groups.reroute.to_list()], "reroute: Freerouting's")
    return analysistest.end(env)

autoroute_ses_action_test = analysistest.make(_autoroute_ses_action_impl)

def _autoroute_krt_action_impl(ctx):
    env = analysistest.begin(ctx)
    by = {}
    for a in analysistest.target_actions(env):
        by.setdefault(a.mnemonic, []).append(a)
    for m in ["KrtRoute", "KrtFinish"]:
        asserts.equals(env, 1, len(by.get(m, [])), "%s actions" % m)
    for m in ["KicadDsn", "Freerouting", "KicadSes"]:
        asserts.equals(env, 0, len(by.get(m, [])), "no %s action with router = krt" % m)
    if "KrtRoute" in by:
        route = by["KrtRoute"][0]
        args = _tool_args(route)
        tool = route.argv[route.argv.index("--") + 1]
        asserts.true(env, "python_3_14" in tool and tool.endswith("/bin/python3"), "the tool is rules_python's interpreter: %s" % tool)
        asserts.equals(env, ["-B", "-s", "-P"], args[:3], "no .pyc, no user site, no script directory on sys.path")
        asserts.true(env, args[3].endswith("/krt/krt_route.py"), "the interpreter runs krt_route.py: %s" % args[3])
        paths = [args[i + 1] for i in range(len(args) - 1) if args[i] == "--pythonpath"]
        for wheel in ["numpy", "scipy", "shapely"]:
            asserts.true(env, len([p for p in paths if wheel in p]) == 1, "%s's directory on --pythonpath: %s" % (wheel, paths))
        inputs = [f.path for f in route.inputs.to_list()]
        asserts.true(env, tool in inputs, "the interpreter is an input")
        asserts.true(env, args[3] in inputs, "krt_route.py is an input")
        for p in paths:
            asserts.true(env, len([i for i in inputs if i.startswith(p + "/")]) > 0, "the files under %s are inputs" % p)
        asserts.true(env, len([i for i in inputs if i.endswith("/py_router/route.py")]) == 1, "the release's route.py is an input")
        asserts.true(env, "--krt_root" in args, "krt_route gets the release's root")
        asserts.true(env, "--escalation" in args and args[args.index("--escalation") + 1] == "board", "krt_args reach route.py")
        argv = route.argv
        envs = [argv[i + 1] for i in range(len(argv) - 1) if argv[i] == "--env"]
        asserts.true(env, "PYTHONHASHSEED=0" in envs, "a fixed hash seed: %s" % envs)
        asserts.true(env, "OPENBLAS_NUM_THREADS=1" in envs, "one BLAS thread: %s" % envs)
        absenvs = [argv[i + 1].split("=")[0] for i in range(len(argv) - 1) if argv[i] == "--env-abs"]
        for name in ["KICAD_CLI", "KICAD_PYTHON"]:
            asserts.true(env, name in absenvs, "%s points at the toolchain: %s" % (name, absenvs))
    if "KrtFinish" in by:
        fin = _tool_args(by["KrtFinish"][0])
        asserts.equals(env, "-I", fin[0], "isolated Python")
        asserts.true(env, fin[2].endswith("/autoroute/krt_finish.py"), "the finish script: %s" % fin[2])
        asserts.false(env, "--allow_unrouted" in fin, "unrouted fails by default")
    files = [f.basename for f in analysistest.target_under_test(env)[DefaultInfo].files.to_list()]
    asserts.equals(env, ["routed_krt_board.kicad_pcb"], files)
    return analysistest.end(env)

autoroute_krt_action_test = analysistest.make(_autoroute_krt_action_impl)
