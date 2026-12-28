<!-- SPDX-License-Identifier: Apache-2.0 -->
[![Test](https://github.com/filmil/bazel_rules_kicad/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/filmil/bazel_rules_kicad/actions/workflows/test.yml)
[![Tag and Release](https://github.com/filmil/bazel_rules_kicad/actions/workflows/tag-and-release.yml/badge.svg)](https://github.com/filmil/bazel_rules_kicad/releases)
[![Publish to my Bazel registry](https://github.com/filmil/bazel_rules_kicad/actions/workflows/publish.yml/badge.svg)](https://github.com/filmil/bazel_rules_kicad/actions/workflows/publish.yml)
[![Publish on Bazel Central Registry](https://github.com/filmil/bazel_rules_kicad/actions/workflows/publish-bcr.yml/badge.svg)](https://github.com/filmil/bazel_rules_kicad/actions/workflows/publish-bcr.yml)

# hdlf_rules_kicad

Hermetic Bazel rules for KiCad schematics and boards.
The build checks a design (ERC, DRC) and makes its outputs (PDF, netlist,
BOM, Gerbers, drill, position, STEP, schematic and board renders).
Every tool comes from a Bazel toolchain, so nothing needs to be installed
on the machine, and two builds give byte-identical outputs.

Only Linux x86_64 hosts are supported.

## Using it

In `MODULE.bazel`:

```starlark
bazel_dep(name = "hdlf_rules_kicad", version = "0.0.1")

# KiCad's symbol and footprint libraries, for designs that use them.
kicad = use_extension("@hdlf_rules_kicad//kicad:extensions.bzl", "kicad")
use_repo(kicad, "kicad_libs")
```

`.bazelrc`, while the module is only in the filmil registry:

```
common --registry=https://raw.githubusercontent.com/filmil/bazel-registry/main
common --registry=https://bcr.bazel.build
```

In a `BUILD.bazel` next to the design's files, a schematic and its board,
checked, and made into the files a fab house takes:

```starlark
load(
    "@hdlf_rules_kicad//kicad:defs.bzl",
    "kicad_bom",
    "kicad_drc_test",
    "kicad_drill",
    "kicad_erc_test",
    "kicad_gerbers",
    "kicad_pcb",
    "kicad_pos",
    "kicad_render",
    "kicad_sch_pdf",
    "kicad_schematic",
)

kicad_schematic(
    name = "sch",
    srcs = ["power.kicad_sch"],  # the other sheets
    project = "main.kicad_pro",
    root = "main.kicad_sch",
    deps = ["@kicad_libs//:standard"],
)

kicad_erc_test(
    name = "erc_test",
    schematic = ":sch",
)

kicad_pcb(
    name = "pcb",
    board = "main.kicad_pcb",
    schematic = ":sch",
)

kicad_drc_test(
    name = "drc_test",
    pcb = ":pcb",
)

kicad_sch_pdf(
    name = "sch_pdf",
    schematic = ":sch",
)

kicad_bom(
    name = "bom",
    schematic = ":sch",
)

kicad_gerbers(
    name = "gerbers",
    pcb = ":pcb",
)

kicad_drill(
    name = "drill",
    pcb = ":pcb",
)

kicad_pos(
    name = "pos",
    pcb = ":pcb",
)

kicad_render(
    name = "render",
    pcb = ":pcb",
)
```

The board takes the schematic's libraries; `kicad_pcb(deps = [...])`
adds any the schematic does not bring.
`bazel test //...` runs ERC and DRC; `bazel build //...` makes the PDF,
BOM, Gerbers, drill and position files, and the renders. The DRC test
also checks that the board follows the schematic (schematic parity).
`integration/e2e` is a complete example, built as a user of the module
builds it.

The rules are documented in [docs/defs.md](docs/defs.md), and the module
extensions (the KiCad version, the libraries and the 3D models) in
[docs/extensions.md](docs/extensions.md).

### Autorouting

`kicad_autoroute` routes a board with Freerouting
(https://github.com/freerouting/freerouting): KiCad exports it as
Specctra DSN, Freerouting routes it headless, and KiCad imports the
routes. Its output is a `.kicad_pcb` for `kicad_pcb` and the DRC:

```starlark
kicad_pcb(
    name = "placed",
    board = "placed.kicad_pcb",  # parts placed, pads on nets, no copper
    design_rules = "fab.kicad_dru",
    schematic = ":sch",
)

kicad_autoroute(
    name = "routed",
    pcb = ":placed",
)

kicad_pcb(
    name = "pcb",
    board = ":routed",
    design_rules = "fab.kicad_dru",
    schematic = ":sch",
)
```

Freerouting keeps the largest copper clearance of the design rules, runs
on one thread with its telemetry and analytics off and without network,
and the build fails if it leaves a connection unrouted. Whether the
routes are good is the DRC's to say. The module registers Freerouting
2.5.0 on rules_java's JDK 25, both fetched only when a build uses
`kicad_autoroute`, with or without `ses`.

Freerouting does not always route a board the same way: it has given two
routes from byte-identical inputs, for a reason not yet known. For a
board that must not change, commit the route.
`kicad_autoroute(ses = "routed.ses")` imports Freerouting's session from
the source tree instead of routing. The build fails if a part has moved
since that session was routed, and says how to route again
(`--output_groups=reroute`).

`kicad_autoroute(router = "krt")` routes with KiCadRoutingTools instead
(https://github.com/drandyhaas/KiCadRoutingTools, issue #104). It works
on the `.kicad_pcb` itself, honours the design rules, conditional ones
included, and gives the same board on every build, so it needs no
committed route. It runs on rules_python's Python 3.14 with pinned numpy,
scipy and shapely, all fetched only for a target that sets
`router = "krt"`. On hdlf_example_sensor's board it routed DRC-clean with
13 % less track and 7 more vias than Freerouting. Under Bazel 8 it needs
a registered C++ toolchain, as rules_python's rules do there.

### Copper pours

A zone, such as a GND pour, is only an outline until KiCad fills it, and
kicad-cli has no command that does. `kicad_fill_zones` runs KiCad's own
zone filler, in the KiCad toolchain's Python, with the board's design
rules, after routing:

```starlark
kicad_autoroute(
    name = "routed",
    allow_unrouted = True,  # a zone's net is left to the zone
    pcb = ":placed",        # with a GND zone, unfilled
)

kicad_pcb(
    name = "routed_pcb",
    board = ":routed",
    design_rules = "fab.kicad_dru",  # the fill keeps these clearances
    schematic = ":sch",
)

kicad_fill_zones(
    name = "filled",       # filled.kicad_pcb
    pcb = ":routed_pcb",
)

kicad_pcb(
    name = "pcb",
    board = ":filled",
    design_rules = "fab.kicad_dru",
    schematic = ":sch",
)
```

Freerouting leaves a zone's net to the zone, so route with
`kicad_autoroute(allow_unrouted = True)`. That lets every net stay
unrouted, so run `kicad_drc_test` on the filled board before making
anything from it: it fails on any unconnected item. Keep-outs stay empty, and the
build fails if a zone comes out empty.
Its output group `report` lists each zone's net, layers and filled area.

### 3D models

`kicad_step(models = [...])` puts the parts on the board's STEP model,
and `kicad_render(models = [...])` on its images. Either fails the build
when a part's model is not in the libraries given, and names the
library to add. Without `models`, neither shows any part, and neither
checks. KiCad's 3D model libraries come from their own module
extension:

```starlark
models = use_extension("@hdlf_rules_kicad//kicad:models.bzl", "models")
use_repo(models, "kicad_models")
```

Each library, such as `@kicad_models//:Resistor_SMD`, is fetched over
BitTorrent (rules_bittorrent) from a `.torrent` whose web seed is
https://bt.hdlfactory.com/, and only when a build uses it. With no peers
online, the web seed serves the whole file.

### Merging KiCad files in git

Git merges `.kicad_sch`, `.kicad_pcb` and `.kicad_sym` files line by line.
KiCad's elements span many lines, so a line merge can interleave two of
them or leave a list unclosed, and KiCad no longer loads the file.
`kicad_merge` merges them element by element instead:

* Each top-level element is keyed by its `uuid`: symbols, wires,
  junctions, labels, sheets, footprints, tracks, vias and zones.
  Kinds without a uuid are keyed by name or number: `lib_symbols` is
  merged symbol by symbol, `sheet_instances` path by path, a board's nets
  by number, a library's symbols by name.
* An element added on one side is kept. One deleted on one side and
  unchanged on the other is deleted. One changed on one side takes the
  change.
* An element changed differently on both sides is a conflict. The driver
  names it by its key, leaves your side as it was, and git marks the file
  conflicted.
* Two placed symbols with one reference (both branches added an R1), or
  two nets with one name, are a conflict too: annotate one again.
* Unchanged elements come out byte for byte, so the result diffs well.

To install it for a repository, build the driver, then tell git when to
use it:

```sh
bazel build @hdlf_rules_kicad//kicad:kicad_merge
mkdir -p "$HOME/.local/bin"
cp "$(bazel cquery --output=files @hdlf_rules_kicad//kicad:kicad_merge)" "$HOME/.local/bin/kicad_merge"

git config merge.kicad.name "KiCad S-expression merge"
git config merge.kicad.driver "$HOME/.local/bin/kicad_merge %O %A %B %P"
```

```
# .gitattributes
*.kicad_sch merge=kicad
*.kicad_pcb merge=kicad
*.kicad_sym merge=kicad
```

## Building

```sh
bazel build //...
bazel test //...
cd integration && bazel test //...
```

After changing a `.bzl` file, regenerate the documentation with
`bazel run //docs:update_docs`.
Format with `bazel run //tools:buildifier`, and check hermeticity with
`bazel run //tools:lint`.

## Releasing

The operator runs the `Tag and Release` workflow
(`.github/workflows/tag-and-release.yml`, `workflow_dispatch`).
It picks the next version from the conventional commits since the last
tag, makes the tag, the release and its source archive, and opens a
pull request on the filmil registry. It opens one on the Bazel Central
Registry too only when its `publish_bcr` box is ticked, which it is not by
default. A release already tagged goes to the BCR later with the
`Publish on Bazel Central Registry` workflow
(`.github/workflows/publish-bcr.yml`) and its tag. Either way, run BCR's
presubmit matrix locally first: `.bcr/presubmit.yml` lists its Bazel
versions and platforms; run `cd integration && bazel test //...` once
for each version, with Bazelisk choosing it
(`USE_BAZEL_VERSION=<version> bazelisk test //...`), on each platform.
Both workflows need the repository secret `BCR_PUBLISH_TOKEN`: the filmil
registry's pull request uses it too.

None of the modules published here are published with any sort of guarantee
whatsoever. Use at your own risk.

See the overall description at the [project page][pp].

[pp]: https://hdlfactory.com/post/2025/09/29/getting-ready-for-the-brave-new-bazel-modules-world/

## Licenses

This repository is under the Apache License 2.0 (`LICENSE`).
The prebuilt tools and libraries that the build downloads, with their
versions, sources and licenses:

* KiCad 9.0.9 (https://gitlab.com/kicad/code/kicad), the toolchain:
  GPL-3.0-or-later (https://www.kicad.org/about/licenses/). It is the
  official KiCad 9.0.9 lite AppImage for Linux x86_64, revision 1
  (https://kicad-downloads.s3.cern.ch/appimage/stable/kicad-9.0.9.1-x86_64-lite.AppImage.tar),
  unpacked without running it, pruned, and repacked as a tarball. This
  repository's release `prebuilt-kicad-9.0.9.1` hosts the tarball; its
  notes give the AppImage's sha256. The AppImage bundles the libraries KiCad needs
  (wxWidgets 3.3, Python 3.11 and others), each under its own license.
* KiCad's symbol and footprint libraries 9.0.9
  (https://gitlab.com/kicad/libraries/kicad-symbols,
  https://gitlab.com/kicad/libraries/kicad-footprints), as `@kicad_libs`:
  CC-BY-SA 4.0 with the KiCad libraries exception
  (`third_party/kicad_libs/LICENSE.md`, the upstream `LICENSE.md` that
  each archive carries). This repository's release
  `prebuilt-kicad-libs-9.0.9` mirrors GitLab's archives.
  `//third_party/kicad_libs:standard`, `:symbols` and `:footprints` are
  aliases of the same targets of `@kicad_libs`.
* DejaVu fonts 2.37 (https://github.com/dejavu-fonts/dejavu-fonts), for
  KiCad's outline text: the Bitstream Vera fonts license, with the
  DejaVu changes in the public domain (the archive's `LICENSE`).
* KiCad's 3D models (kicad-packages3D 9.0.9,
  https://gitlab.com/kicad/libraries/kicad-packages3D): CC-BY-SA 4.0 with
  the KiCad libraries exception (`third_party/kicad_models/LICENSE.md`,
  the upstream `LICENSE.md`, carried by each library's archive and by the
  directory the archives are served from).
  Fetched only when a build names a library in `models` of
  `kicad_step` or `kicad_render`.
* rain 2.2.1 (https://github.com/cenkalti/rain), the BitTorrent client
  that rules_bittorrent 2.1.1 runs to fetch the 3D models: MIT. Fetched
  only with the 3D models.
* Freerouting 2.5.0 (https://github.com/freerouting/freerouting), the
  autorouter of `kicad_autoroute`: GPL-3.0 (the jar's `LICENSE`). Its
  release's jar; this repository's release `mirror-freerouting-2.5.0-jar`
  mirrors it. The jar bundles the Java libraries Freerouting needs, each
  under its own license (the jar's `META-INF`). Fetched only when a build
  routes a board.
* Azul Zulu JDK 25 (https://www.azul.com/downloads/), the Java runtime of
  Freerouting, as rules_java's `remotejdk25_linux`: GPL-2.0 with the
  Classpath Exception. rules_java pins and fetches it, only when a build
  routes a board.
* The Go SDK (go1.26.7 with rules_go 0.64.2, https://go.dev): BSD-3-Clause.
  rules_go downloads it to build this module's helpers from source.
* KiCadRoutingTools 0.25.2 (https://github.com/drandyhaas/KiCadRoutingTools):
  MIT (`third_party/kicad_routing_tools/LICENSE`, copied from it), the
  autorouter of `kicad_autoroute(router = "krt")`. The release's KiCad
  plugin zip, `KiCadRoutingTools-0.25.2.zip`, sha256
  `32367e0b7baef645cf4d74fe98352f398f109eec9daef3e7c84c06656aedbc5e`,
  from the GitHub release (this repository's release
  `mirror-kicad-routing-tools-0.25.2` mirrors it): its Python sources, and its prebuilt router
  module `grid_router-linux-x86_64.so` (sha256
  `61bcba22a86e1097de4a0ab1b33679a4eef2911efb2fd242b66461e41908d656`, the
  release's own binary). The module statically links the Rust crates of
  its `rust_router/Cargo.lock`, among them pyo3 (MIT OR Apache-2.0), numpy
  for Rust (BSD-2-Clause), ndarray, rustc-hash and the num crates (MIT OR
  Apache-2.0), and mimalloc with libmimalloc-sys (MIT), which compiles
  Microsoft's mimalloc C library (MIT) into it. Fetched only when a build
  routes with `router = "krt"`, as are the next two.
* CPython 3.14.10 (python-build-standalone 20261026,
  `cpython-3.14.10+20261026-x86_64-unknown-linux-gnu-install_only.tar.gz`,
  sha256 `1b38024924eb7f4cf0cab45d7b871d1f1991354190fccd2625ac7529a43786e2`),
  rules_python 2.4.6's interpreter for `python_version = "3.14.10"`, which
  KiCadRoutingTools runs on: the PSF License; rules_python pins and
  fetches it from GitHub.
* numpy 2.5.5, scipy 1.18.1 and shapely 2.2.0, each its CPython 3.14
  manylinux x86_64 wheel from PyPI, pinned by sha256 in
  `third_party/kicad_routing_tools/requirements_lock.txt`. numpy:
  BSD-3-Clause AND 0BSD AND MIT AND Zlib AND CC0-1.0; numpy's and scipy's
  wheels bundle OpenBLAS (BSD-3-Clause) and the gfortran runtime (GPL-3.0
  with the GCC Runtime Library Exception). scipy: BSD-3-Clause. shapely:
  BSD-3-Clause; its wheel bundles GEOS (LGPL-2.1), used as a shared
  library inside the unmodified wheel.

The integration module's router comparison (`integration/krt` and
`integration/e2e/route_krt_sensor`, issue #104) runs the same
KiCadRoutingTools, Python and wheels, pinned again there (its
`integration/third_party/kicad_routing_tools`), and also downloads, in that
module only:

* kicad-druid 1.2.0 (https://github.com/Cimos/kicad-druid): MIT
  (`integration/third_party/kicad_druid/LICENSE`). Its archive, pinned by
  sha256 as hdlf_rules_fab pins it (bazel_rules_fab's mirror first, then
  GitHub), for the JLCPCB rules of the router comparison
  (`integration/e2e/route_krt_sensor`).
* zig 0.15.2 through hermetic_cc_toolchain 4.3.0, as in the root module
  (BCR, MIT; zig itself MIT): under Bazel 8, rules_python asks for a C++
  toolchain though the comparison compiles nothing, and zig's
  self-contained toolchain answers.
