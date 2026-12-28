# SPDX-License-Identifier: Apache-2.0
"""The KiCadRoutingTools toolchain: the release's files, and krt_route, which
runs its py_router/route.py on rules_python's Python 3.14 with the pinned
wheels (issue #104)."""

KrtToolchainInfo = provider(
    doc = "What a KiCadRoutingTools toolchain offers beyond its `route` tool.",
    fields = {
        "root": "string: the path of the release's plugins/ directory, which holds py_router/.",
        "files": "depset: the release's files route.py reads.",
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
    return [platform_common.ToolchainInfo(
        tools = {"route": ctx.attr.route[DefaultInfo].files_to_run},
        tool_inputs = files,
        krt = KrtToolchainInfo(
            root = root,
            files = files,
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
        "route": attr.label(
            doc = "krt_route, which runs route.py from the release's files.",
            mandatory = True,
            executable = True,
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
