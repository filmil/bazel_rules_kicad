# SPDX-License-Identifier: Apache-2.0
"""krt_python: rules_python's Python 3.14.10 interpreter, krt_route.py and
the pinned wheels, for the KiCadRoutingTools toolchain (issue #104).

The toolchain's action runs the interpreter itself on krt_route.py, with
the wheels' directories given as --pythonpath: no py_binary, so no
bootstrap script, and nothing started through the host's python3 or bash.
This file loads rules_python, so it stays apart from krt_toolchain.bzl,
which every toolchain resolution here loads.
"""

load("@rules_python//python:py_info.bzl", "PyInfo")
load("//kicad/private:krt_toolchain.bzl", "KrtPythonInfo")

_PYTHON_VERSION = str(Label("@rules_python//python/config_settings:python_version"))
_PY_TOOLCHAIN = "@rules_python//python:toolchain_type"

def _python_3_14_impl(_settings, _attr):
    return {_PYTHON_VERSION: "3.14.10"}

_python_3_14 = transition(
    implementation = _python_3_14_impl,
    inputs = [],
    outputs = [_PYTHON_VERSION],
)

def _krt_python_impl(ctx):
    runtime = ctx.toolchains[_PY_TOOLCHAIN].py3_runtime
    if not runtime or not runtime.interpreter:
        fail("%s: the Python toolchain has no interpreter file" % ctx.label)
    imports = depset(transitive = [d[PyInfo].imports for d in ctx.attr.deps]).to_list()
    libs = depset(transitive = [
        t
        for d in ctx.attr.deps
        for t in (d[PyInfo].transitive_sources, d[DefaultInfo].files, d[DefaultInfo].default_runfiles.files)
    ])

    # PyInfo's imports are runfiles paths, <repo>/<dir>. Each one's
    # directory in the execution root comes from a file under it: its
    # exec path minus the part of its short path below the import. This
    # holds for external, generated and sibling-layout files alike.
    pythonpath = []
    for imp in imports:
        prefix = "../" + imp + "/"
        under = [f for f in libs.to_list() if f.short_path.startswith(prefix)]
        if not under:
            fail("%s: no file of the deps is under the import %s" % (ctx.label, imp))
        f = under[0]
        pythonpath.append(f.path[:len(f.path) - len(f.short_path) + len(prefix) - 1])
    return [KrtPythonInfo(
        interpreter = runtime.interpreter,
        script = ctx.file.script,
        pythonpath = pythonpath,
        files = depset([runtime.interpreter, ctx.file.script], transitive = [runtime.files, libs]),
    )]

krt_python = rule(
    implementation = _krt_python_impl,
    doc = "rules_python's Python 3.14.10, a script, and the wheels it imports.",
    # The rule's own configuration picks Python 3.14.10, so the toolchain
    # (from ctx.toolchains, as every tool here) and the wheels are 3.14's.
    cfg = _python_3_14,
    toolchains = [_PY_TOOLCHAIN],
    attrs = {
        "deps": attr.label_list(
            doc = "The wheels (py_library targets of the pip hub).",
            providers = [PyInfo],
        ),
        "script": attr.label(
            doc = "The script the interpreter runs.",
            mandatory = True,
            allow_single_file = [".py"],
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
    },
)
