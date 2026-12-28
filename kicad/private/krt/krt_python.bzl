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

def _python_3_14_impl(_settings, _attr):
    return {_PYTHON_VERSION: "3.14.10"}

_python_3_14 = transition(
    implementation = _python_3_14_impl,
    inputs = [],
    outputs = [_PYTHON_VERSION],
)

def _krt_python_impl(ctx):
    runtime = ctx.attr._py_toolchain[0][platform_common.ToolchainInfo].py3_runtime
    if not runtime or not runtime.interpreter:
        fail("%s: the Python toolchain has no interpreter file" % ctx.label)
    imports = depset(transitive = [d[PyInfo].imports for d in ctx.attr.deps])
    libs = depset(transitive = [d[DefaultInfo].default_runfiles.files for d in ctx.attr.deps])

    # PyInfo's imports are runfiles paths of external repositories,
    # <repo>/<dir>; in the execution root they are external/<repo>/<dir>.
    return [KrtPythonInfo(
        interpreter = runtime.interpreter,
        script = ctx.file.script,
        pythonpath = ["external/" + i for i in imports.to_list()],
        files = depset([ctx.file.script], transitive = [runtime.files, libs]),
    )]

krt_python = rule(
    implementation = _krt_python_impl,
    doc = "rules_python's Python 3.14.10, a script, and the wheels it imports.",
    attrs = {
        "deps": attr.label_list(
            doc = "The wheels (py_library targets of the pip hub).",
            providers = [PyInfo],
            cfg = _python_3_14,
        ),
        "script": attr.label(
            doc = "The script the interpreter runs.",
            mandatory = True,
            allow_single_file = [".py"],
        ),
        "_allowlist_function_transition": attr.label(
            default = "@bazel_tools//tools/allowlists/function_transition_allowlist",
        ),
        "_py_toolchain": attr.label(
            default = "@rules_python//python:current_py_toolchain",
            cfg = _python_3_14,
        ),
    },
)
