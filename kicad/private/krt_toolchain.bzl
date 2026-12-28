# SPDX-License-Identifier: Apache-2.0
"""The KiCadRoutingTools toolchain: the release's files, and rules_python's
Python 3.14 interpreter, which runs krt_route.py with the pinned wheels on
its path (issue #104). Nothing starts through the host: no python3, no
bash."""

KrtPythonInfo = provider(
    doc = "rules_python's interpreter, krt_route.py and the wheels it imports (//kicad/private/krt:krt_python).",
    fields = {
        "interpreter": "File: the Python interpreter.",
        "script": "File: krt_route.py.",
        "pythonpath": "list of strings: the wheels' import directories, relative to the execution root.",
        "files": "depset: the interpreter's files, the script and the wheels' files.",
    },
)

KrtToolchainInfo = provider(
    doc = "What a KiCadRoutingTools toolchain offers beyond its `route` tool.",
    fields = {
        "root": "string: the path of the release's plugins/ directory, which holds py_router/.",
        "files": "depset: the release's files route.py reads.",
        "script": "File: krt_route.py, which the `route` tool (the interpreter) runs.",
        "pythonpath": "list of strings: the wheels' import directories, for krt_route.py's --pythonpath.",
        "version": "string: KiCadRoutingTools' version, such as \"0.25.2\".",
    },
)

def _krt_toolchain_impl(ctx):
    route_py = ctx.file.route_py
    parent = route_py.dirname
    if route_py.basename != "route.py" or not (parent == "py_router" or parent.endswith("/py_router")):
        fail("route_py: %s is not <root>/py_router/route.py" % route_py.path)
    root = parent[:-len("py_router")].rstrip("/") or "."
    files = depset([route_py] + ctx.files.files)
    python = ctx.attr.python[KrtPythonInfo]
    return [platform_common.ToolchainInfo(
        tools = {"route": python.interpreter},
        tool_inputs = depset(transitive = [files, python.files]),
        krt = KrtToolchainInfo(
            root = root,
            files = files,
            script = python.script,
            pythonpath = python.pythonpath,
            version = ctx.attr.version,
        ),
    )]

krt_toolchain = rule(
    implementation = _krt_toolchain_impl,
    doc = """A KiCadRoutingTools toolchain, for `@hdlf_rules_kicad//kicad:krt_toolchain_type`.
hdlf_rules_kicad registers one (//kicad/toolchains:krt).""",
    attrs = {
        "files": attr.label(
            doc = "The release's files that route.py reads.",
            mandatory = True,
            allow_files = True,
            cfg = "exec",
        ),
        "python": attr.label(
            doc = "The interpreter, krt_route.py and the wheels (a krt_python target).",
            mandatory = True,
            providers = [KrtPythonInfo],
            cfg = "exec",
        ),
        "route_py": attr.label(
            doc = "The release's py_router/route.py.",
            mandatory = True,
            allow_single_file = True,
            cfg = "exec",
        ),
        "version": attr.string(
            doc = "KiCadRoutingTools' version, such as \"0.25.2\".",
            mandatory = True,
        ),
    },
)
