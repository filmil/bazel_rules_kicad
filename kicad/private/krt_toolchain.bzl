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

# rules_python's default bootstrap starts a py_binary through the host's
# python3 (#!/usr/bin/env python3), which a hermetic action must not use
# and a CI container may not have. "script" starts it on rules_python's own
# interpreter. A .bazelrc line would set it only for this repository's own
# builds, so the tool's edge sets it, for every user of the module.
_BOOTSTRAP_IMPL = str(Label("@rules_python//python/config_settings:bootstrap_impl"))

def _script_bootstrap_impl(_settings, _attr):
    return {_BOOTSTRAP_IMPL: "script"}

_script_bootstrap = transition(
    implementation = _script_bootstrap_impl,
    inputs = [],
    outputs = [_BOOTSTRAP_IMPL],
)

def _py_script_tool_impl(ctx):
    binary = ctx.attr.binary[0][DefaultInfo]
    exe = binary.files_to_run.executable
    out = ctx.actions.declare_file(ctx.label.name)
    ctx.actions.symlink(output = out, target_file = exe, is_executable = True)
    return [DefaultInfo(
        executable = out,
        runfiles = ctx.runfiles(files = [exe]).merge(binary.default_runfiles),
    )]

py_script_tool = rule(
    implementation = _py_script_tool_impl,
    doc = """A py_binary built with rules_python's script bootstrap, as a tool.
Its runfiles are its own (<name>.runfiles), where the bootstrap looks first.""",
    attrs = {
        "binary": attr.label(
            doc = "The py_binary.",
            mandatory = True,
            executable = True,
            cfg = _script_bootstrap,
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
    executable = True,
)
