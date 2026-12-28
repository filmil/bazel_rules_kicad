<!-- Generated with Stardoc: http://skydoc.bazel.build -->

Public API of hdlf_rules_kicad.

Load every rule from this file:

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
    "kicad_schematic",
    "kicad_step",
)
```

This file is the only public entry point; everything under `//kicad/private`
may change without notice.

<a id="freerouting_toolchain"></a>

## freerouting_toolchain

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "freerouting_toolchain")

freerouting_toolchain(<a href="#freerouting_toolchain-name">name</a>, <a href="#freerouting_toolchain-jar">jar</a>, <a href="#freerouting_toolchain-java_runtime">java_runtime</a>, <a href="#freerouting_toolchain-version">version</a>)
</pre>

A Freerouting toolchain, for `@hdlf_rules_kicad//kicad:freerouting_toolchain_type`.

hdlf_rules_kicad registers one: Freerouting's jar, pinned by sha256, on
rules_java's JDK 25. A user who wants another declares their own:

```starlark
load("@hdlf_rules_kicad//kicad:defs.bzl", "freerouting_toolchain")

freerouting_toolchain(
    name = "my_freerouting_impl",
    jar = "@my_freerouting//file",
    java_runtime = "@remotejdk25_linux//:jdk",
    version = "2.5.0",
)

toolchain(
    name = "my_freerouting",
    exec_compatible_with = ["@platforms//os:linux", "@platforms//cpu:x86_64"],
    target_settings = ["@hdlf_rules_kicad//kicad/toolchains:stub_off"],
    toolchain = ":my_freerouting_impl",
    toolchain_type = "@hdlf_rules_kicad//kicad:freerouting_toolchain_type",
)
```

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="freerouting_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="freerouting_toolchain-jar"></a>jar |  Freerouting's jar.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="freerouting_toolchain-java_runtime"></a>java_runtime |  The Java runtime (a `java_runtime`) that runs the jar.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="freerouting_toolchain-version"></a>version |  Freerouting's version, such as "2.5.0".   | String | required |  |


<a id="kicad_bom"></a>

## kicad_bom

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_bom")

kicad_bom(<a href="#kicad_bom-name">name</a>, <a href="#kicad_bom-exclude_dnp">exclude_dnp</a>, <a href="#kicad_bom-fields">fields</a>, <a href="#kicad_bom-group_by">group_by</a>, <a href="#kicad_bom-labels">labels</a>, <a href="#kicad_bom-schematic">schematic</a>, <a href="#kicad_bom-sort_field">sort_field</a>)
</pre>

A schematic's bill of materials, as CSV.

```starlark
kicad_bom(
    name = "bom",
    schematic = ":sch",
)
```

The output is `<name>.csv` (or `<name>` when the name already ends in
`.csv`). The first row holds the labels; each other row is a group of
parts with the same values of `group_by`, sorted by `sort_field`. Fields
are quoted with `"`, separated with `,`, and the references of a group are
listed one by one (`R1,R2,R3`), never as a range. Every option is passed
to kicad-cli that shapes the output (no project preset applies), so the
columns do not change with its defaults.

The default grouping has `${DNP}`, so a do-not-populate part gets a row
of its own: grouped by value and footprint only, it joins the row of its
twins, which then counts it and says DNP for all of them.

`fields` takes symbol fields (`Reference`, `Value`, `Footprint`, or any
field of the parts) and kicad-cli's own: `${QUANTITY}`, `${DNP}`,
`${ITEM_NUMBER}`. Parts marked "exclude from BOM" are left out, and so,
with `exclude_dnp`, are parts marked "do not populate". The output has no
time stamp.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_bom-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_bom-exclude_dnp"></a>exclude_dnp |  Leave out parts marked "do not populate".   | Boolean | optional |  `False`  |
| <a id="kicad_bom-fields"></a>fields |  The columns, in order: symbol fields or kicad-cli's ${...} fields.   | List of strings | optional |  `["Reference", "Value", "Footprint", "${QUANTITY}", "${DNP}"]`  |
| <a id="kicad_bom-group_by"></a>group_by |  Parts with the same values of these fields share a row; each must be in `fields`. Empty: one row per part.   | List of strings | optional |  `["Value", "Footprint", "${DNP}"]`  |
| <a id="kicad_bom-labels"></a>labels |  The header of each column, in the order of `fields`.   | List of strings | optional |  `["Refs", "Value", "Footprint", "Qty", "DNP"]`  |
| <a id="kicad_bom-schematic"></a>schematic |  The schematic (`kicad_schematic`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="kicad_bom-sort_field"></a>sort_field |  The field the rows are sorted by, ascending.   | String | optional |  `"Reference"`  |


<a id="kicad_drc_report"></a>

## kicad_drc_report

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_drc_report")

kicad_drc_report(<a href="#kicad_drc_report-name">name</a>, <a href="#kicad_drc_report-pcb">pcb</a>)
</pre>

KiCad's DRC report of a board, in JSON.

kicad-cli runs on the board's staged project (`kicad_pcb`), so it finds
footprints only through the project's library tables, and reads the
design rules (`design_rules`) where KiCad expects them, next to the board.
When the board follows a schematic, the report also has the schematic
parity check: footprints and nets that differ from the schematic. It lists
every violation of severity error or warning, and every unconnected item;
which checks have which severity is the design's own setting. The report's
date is removed (spec D2), so the same board gives the same bytes.

KiCad drops a design rules file it cannot read, without a word: its
built-in checks still run, but none of the file's rules do, and DRC still
passes (kicad#25848). So with `design_rules`, the rule also
runs DRC on a canary board, with a copy of the rule file that has a canary
rule appended; that report is the output group `canary`, and
`kicad_drc_test` fails unless it has the canary's violation.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_drc_report-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_drc_report-pcb"></a>pcb |  The board (`kicad_pcb`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_drill"></a>

## kicad_drill

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_drill")

kicad_drill(<a href="#kicad_drill-name">name</a>, <a href="#kicad_drill-map_format">map_format</a>, <a href="#kicad_drill-pcb">pcb</a>, <a href="#kicad_drill-separate_th">separate_th</a>)
</pre>

A board's drill files, Excellon, in one directory.

```starlark
kicad_drill(
    name = "drill",
    pcb = ":pcb",
)
```

The output is the directory `<name>`, with `<board>.drl`, every hole of
the board in one Excellon file, in millimetres with decimal coordinates
from the board's origin. With `separate_th = True` there are two files
instead, `<board>-PTH.drl` and `<board>-NPTH.drl`, for a board house that
drills plated and unplated holes apart; kicad-cli writes the NPTH file even
for a board with no unplated holes.

With `map_format` set, each drill file gets a map beside it, a drawing of
its holes by size: `<board>-drl_map.gbr` for `gerberx2`, or
`<board>-drl_map.pdf` for `pdf` (`<board>-PTH-drl_map.gbr` and so on with
`separate_th`).

The time stamps, the date of the drill file's header and the map's, are set
to `--@hdlf_rules_kicad//kicad:source_date_epoch` (default 1970-01-01), so the
same board gives the same bytes.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_drill-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_drill-map_format"></a>map_format |  The drill map's format, `gerberx2` or `pdf`; empty for no map.   | String | optional |  `""`  |
| <a id="kicad_drill-pcb"></a>pcb |  The board (`kicad_pcb`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="kicad_drill-separate_th"></a>separate_th |  Plated and unplated holes in two files, `-PTH` and `-NPTH`, rather than one.   | Boolean | optional |  `False`  |


<a id="kicad_erc_report"></a>

## kicad_erc_report

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_erc_report")

kicad_erc_report(<a href="#kicad_erc_report-name">name</a>, <a href="#kicad_erc_report-schematic">schematic</a>)
</pre>

KiCad's ERC report of a schematic, in JSON.

kicad-cli runs on the schematic's staged project, so it finds symbols and
footprints only through the project's library tables. The report lists
every violation of severity error or warning; which checks have which
severity is the design's own setting, in its project file. The report's
date is removed (spec D2), so the same schematic gives the same bytes.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_erc_report-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_erc_report-schematic"></a>schematic |  The schematic (`kicad_schematic`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_fill_zones"></a>

## kicad_fill_zones

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_fill_zones")

kicad_fill_zones(<a href="#kicad_fill_zones-name">name</a>, <a href="#kicad_fill_zones-pcb">pcb</a>)
</pre>

A board with its zones filled by KiCad's own zone filler.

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
from it, such as Gerbers: it fails on any unconnected item.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_fill_zones-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_fill_zones-pcb"></a>pcb |  The board whose zones to fill (`kicad_pcb`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_gerbers"></a>

## kicad_gerbers

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_gerbers")

kicad_gerbers(<a href="#kicad_gerbers-name">name</a>, <a href="#kicad_gerbers-layers">layers</a>, <a href="#kicad_gerbers-pcb">pcb</a>)
</pre>

A board's Gerber files, and its Gerber job file, in one directory.

```starlark
kicad_gerbers(
    name = "gerbers",
    pcb = ":pcb",
)
```

The output is the directory `<name>`, with one file per layer the board
has (`<board>-F_Cu.gtl`, `<board>-Edge_Cuts.gm1`, ...) and
`<board>-job.gbrjob`. The files are Gerber X2, with netlist attributes, 6
decimals and Protel file extensions.

The default `layers` lists every copper layer KiCad has; kicad-cli skips
the ones a board does not have, so a board gets all of its copper layers,
however many. Besides copper: paste, silkscreen and mask on both sides,
and the board outline. The time stamps are set to
`--@hdlf_rules_kicad//kicad:source_date_epoch` (default 1970-01-01), so the
same board gives the same bytes.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_gerbers-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_gerbers-layers"></a>layers |  The layers to plot, by KiCad's names (F.Cu, In1.Cu, Edge.Cuts, ...). Layers the board does not have are skipped. The default is `DEFAULT_GERBER_LAYERS` from `@hdlf_rules_kicad//kicad:defs.bzl`; to add a layer, write `layers = DEFAULT_GERBER_LAYERS + ["F.Fab"]`.   | List of strings | optional |  `["F.Cu", "In1.Cu", "In2.Cu", "In3.Cu", "In4.Cu", "In5.Cu", "In6.Cu", "In7.Cu", "In8.Cu", "In9.Cu", "In10.Cu", "In11.Cu", "In12.Cu", "In13.Cu", "In14.Cu", "In15.Cu", "In16.Cu", "In17.Cu", "In18.Cu", "In19.Cu", "In20.Cu", "In21.Cu", "In22.Cu", "In23.Cu", "In24.Cu", "In25.Cu", "In26.Cu", "In27.Cu", "In28.Cu", "In29.Cu", "In30.Cu", "B.Cu", "F.Paste", "B.Paste", "F.Silkscreen", "B.Silkscreen", "F.Mask", "B.Mask", "Edge.Cuts"]`  |
| <a id="kicad_gerbers-pcb"></a>pcb |  The board (`kicad_pcb`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_layers"></a>

## kicad_layers

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_layers")

kicad_layers(<a href="#kicad_layers-name">name</a>, <a href="#kicad_layers-layers">layers</a>, <a href="#kicad_layers-mirror">mirror</a>, <a href="#kicad_layers-options">options</a>, <a href="#kicad_layers-pcb">pcb</a>, <a href="#kicad_layers-png_dpi">png_dpi</a>)
</pre>

Layers of a board plotted flat, as one SVG, and optionally a PNG.

```starlark
kicad_layers(
    name = "b_cu",
    pcb = ":pcb",
    layers = ["B.Cu", "Edge.Cuts"],
    mirror = True,
    png_dpi = 600,
)
```

The outputs are `<name>.svg` and, when `png_dpi` is set, `<name>.png`;
the output groups `svg` and `png` hold one each, for a rule that takes
a single file (`filegroup(srcs = [":b_cu"], output_group = "png")`).
They are drawn by `kicad-cli pcb export svg` with every option that
shapes the plot given: all layers in one image, cut to the board's area,
with no drawing sheet, and drill holes at their real size. The colors are
those of KiCad's default theme unless `options` says otherwise.

kicad-cli writes the time of the plot into the SVG's `<title>`; the
normalize toolchain sets it to `--@hdlf_rules_kicad//kicad:source_date_epoch`,
so the same board gives the same bytes. The PNG is drawn from the SVG by
svgpng, as `kicad_sch_render` draws its sheets. KiCad writes text as
strokes, so no font is read.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_layers-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_layers-layers"></a>layers |  The layers, by KiCad's untranslated names, such as `F.Cu`, `F.Silkscreen` and `Edge.Cuts`. All are drawn in one image.   | List of strings | required |  |
| <a id="kicad_layers-mirror"></a>mirror |  Mirror the plot, as the board's bottom is seen from below.   | Boolean | optional |  `False`  |
| <a id="kicad_layers-options"></a>options |  More `kicad-cli pcb export svg` options, such as `--black-and-white` or `--sketch-pads-on-fab-layers`, in their long forms. Not the ones the rule sets: the output, the layers, `--mirror`, the mode, the page size, the drawing sheet and the drill shape.   | List of strings | optional |  `[]`  |
| <a id="kicad_layers-pcb"></a>pcb |  The board (`kicad_pcb`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="kicad_layers-png_dpi"></a>png_dpi |  Also draw `<name>.png`, at this many dots per inch: 600 makes a 50 mm board about 1180 pixels wide. 0, the default, draws no PNG.   | Integer | optional |  `0`  |


<a id="kicad_lib_tables"></a>

## kicad_lib_tables

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_lib_tables")

kicad_lib_tables(<a href="#kicad_lib_tables-name">name</a>, <a href="#kicad_lib_tables-library">library</a>)
</pre>

Writes `<name>/sym-lib-table` and `<name>/fp-lib-table` for a library.

The project directory is `<name>/` next to the tables, as when a rule puts
a design's files there. The rules that run KiCad write their own tables
the same way.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_lib_tables-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_lib_tables-library"></a>library |  The libraries the tables list.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_library"></a>

## kicad_library

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_library")

kicad_library(<a href="#kicad_library-name">name</a>, <a href="#kicad_library-deps">deps</a>, <a href="#kicad_library-footprints">footprints</a>, <a href="#kicad_library-symbols">symbols</a>)
</pre>

Symbol and footprint libraries for KiCad (spec H4).

A symbol library is one `.kicad_sym` file; its nickname is the file name
without the extension. A footprint library is a `<nickname>.pretty`
directory; list its `.kicad_mod` files. Files of other kinds in
`footprints` (a README) are ignored.

```starlark
kicad_library(
    name = "my_parts",
    symbols = ["My_Parts.kicad_sym"],
    footprints = glob(["My_Parts.pretty/*.kicad_mod"]),
    deps = ["@kicad_libs//:standard"],
)
```

`@kicad_libs//:standard` holds the KiCad 9 symbol and footprint libraries,
pinned by sha256. Rules that run KiCad on a design generate its
`sym-lib-table` and `fp-lib-table` from these, with paths relative to the
project (see `kicad_lib_tables`), so KiCad never reads a library from the
host.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_library-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_library-deps"></a>deps |  Other libraries to include. A nickname may appear only once.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_library-footprints"></a>footprints |  The files of `.pretty` directories.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_library-symbols"></a>symbols |  `.kicad_sym` files.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |


<a id="kicad_netlist"></a>

## kicad_netlist

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_netlist")

kicad_netlist(<a href="#kicad_netlist-name">name</a>, <a href="#kicad_netlist-schematic">schematic</a>)
</pre>

A schematic's netlist, in KiCad's s-expression format (`.net`).

```starlark
kicad_netlist(
    name = "netlist",
    schematic = ":sch",
)
```

The output is `<name>.net` (or `<name>` when the name already ends in
`.net`). It lists the parts (reference, value, footprint, symbol) and the
nets with the pins on each. `kicad_pcb` takes it as `netlist`, and rules_netlist
compares netlists. KiCad writes the export's date and the absolute paths
of the schematic and of its libraries into the header. The date is set
to `--@hdlf_rules_kicad//kicad:source_date_epoch` (default 1970-01-01) and the
paths are cut to file names (spec D2, no time stamps in outputs), so the
same schematic gives the same bytes in any build directory.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_netlist-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_netlist-schematic"></a>schematic |  The schematic (`kicad_schematic`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_pcb"></a>

## kicad_pcb

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_pcb")

kicad_pcb(<a href="#kicad_pcb-name">name</a>, <a href="#kicad_pcb-deps">deps</a>, <a href="#kicad_pcb-board">board</a>, <a href="#kicad_pcb-design_rules">design_rules</a>, <a href="#kicad_pcb-netlist">netlist</a>, <a href="#kicad_pcb-project">project</a>, <a href="#kicad_pcb-schematic">schematic</a>)
</pre>

A KiCad board, with the schematic or netlist it follows.

```starlark
kicad_pcb(
    name = "pcb",
    board = "main.kicad_pcb",
    schematic = ":sch",
    design_rules = "main.kicad_dru",
)
```

It runs no KiCad. It stages a KiCad project in `<name>_project/`: the
board as `<root name>.kicad_pcb` next to the schematic's sheets (KiCad
finds a board's schematic by that name), the design rules as
`<root name>.kicad_dru`, the project file (`project`, else the
schematic's), and library tables with the libraries of the schematic and
of `deps`. With `netlist` instead of `schematic`, the names come from the
board's: `<board name>.kicad_pcb`, `<board name>.net` and
`<board name>.kicad_dru`. Every rule that runs KiCad on the board reads
`KicadPcbInfo`.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_pcb-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_pcb-deps"></a>deps |  More libraries (`kicad_library`), for footprints the schematic does not bring.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_pcb-board"></a>board |  The board.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="kicad_pcb-design_rules"></a>design_rules |  Custom design rules (.kicad_dru).   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="kicad_pcb-netlist"></a>netlist |  A KiCad netlist, for a circuit with no schematic (such as one written in code). Give this or `schematic`.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="kicad_pcb-project"></a>project |  The project file (.kicad_pro). Default: the schematic's, else an empty one.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="kicad_pcb-schematic"></a>schematic |  The schematic (`kicad_schematic`). Give this or `netlist`.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |


<a id="kicad_pos"></a>

## kicad_pos

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_pos")

kicad_pos(<a href="#kicad_pos-name">name</a>, <a href="#kicad_pos-bottom_negate_x">bottom_negate_x</a>, <a href="#kicad_pos-exclude_dnp">exclude_dnp</a>, <a href="#kicad_pos-exclude_th">exclude_th</a>, <a href="#kicad_pos-pcb">pcb</a>, <a href="#kicad_pos-smd_only">smd_only</a>, <a href="#kicad_pos-use_drill_file_origin">use_drill_file_origin</a>)
</pre>

A board's footprint positions, as CSV, for a pick-and-place machine.

```starlark
kicad_pos(
    name = "pos",
    pcb = ":pcb",
)
```

The output is `<name>.csv` (or `<name>` when the name already ends in
`.csv`), with the parts of both sides in one file. The first row is
`Ref,Val,Package,PosX,PosY,Rot,Side`; each other row is one footprint,
with its position in millimetres, its rotation in degrees, and its side,
`top` or `bottom`. Positions are measured from the top-left corner of
KiCad's page, with Y growing upwards, so every part on the page has a
negative Y. With `use_drill_file_origin`, they are measured from the
board's drill and place file origin instead, which a pick-and-place machine
usually wants. The output has no time stamp.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_pos-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_pos-bottom_negate_x"></a>bottom_negate_x |  Negate the X of parts on the bottom side, as seen from below.   | Boolean | optional |  `False`  |
| <a id="kicad_pos-exclude_dnp"></a>exclude_dnp |  Leave out parts marked "do not populate".   | Boolean | optional |  `False`  |
| <a id="kicad_pos-exclude_th"></a>exclude_th |  Leave out footprints that have a through-hole pad.   | Boolean | optional |  `False`  |
| <a id="kicad_pos-pcb"></a>pcb |  The board (`kicad_pcb`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="kicad_pos-smd_only"></a>smd_only |  List only footprints marked SMD.   | Boolean | optional |  `False`  |
| <a id="kicad_pos-use_drill_file_origin"></a>use_drill_file_origin |  Measure positions from the board's drill and place file origin, not from the top-left corner of the page.   | Boolean | optional |  `False`  |


<a id="kicad_render"></a>

## kicad_render

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_render")

kicad_render(<a href="#kicad_render-name">name</a>, <a href="#kicad_render-height">height</a>, <a href="#kicad_render-models">models</a>, <a href="#kicad_render-pcb">pcb</a>, <a href="#kicad_render-width">width</a>)
</pre>

A board's top and bottom, rendered in 3D as PNG images.

```starlark
kicad_render(
    name = "render",
    pcb = ":pcb",
)
```

The outputs are `<name>/top.png` and `<name>/bottom.png`: the board seen
from above and from below, in the colors of its stackup, on KiCad's
opaque background. kicad-cli renders them with its raytracer on the CPU,
so no display and no GPU are needed.

KiCad makes the image a little smaller than `width` by `height`: 1600 by
900 gives 1568 by 872. The quality is KiCad's basic one, the only one
that gives the same bytes on every run. The PNGs hold no time stamp and
no text, so the same board gives the same bytes.

Without `models`, the images show no 3D models of the parts: the KiCad
toolchain does not include KiCad's 3D model libraries. With `models`,
they show the parts whose footprints name a model in those libraries:

```starlark
kicad_render(
    name = "render",
    models = [
        "@kicad_models//:LED_SMD",
        "@kicad_models//:Resistor_SMD",
    ],
    pcb = ":pcb",
)
```

Only the libraries listed are fetched (over BitTorrent; see
`@hdlf_rules_kicad//kicad:models.bzl`). With `models`, the build fails
when a part's model is not in them, and names the part and the library
to add, as for `kicad_step`. A model under `${KIPRJMOD}`, or a relative
one, must be next to the board; one under no variable KiCad's libraries
use fails too, as the build cannot give it. Hidden models are left out
of that check, as KiCad leaves them out of the image.

A pull request that changes a board attaches these images (AGENTS.md
rule 5).

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_render-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_render-height"></a>height |  The image height asked of KiCad, in pixels; at least 64.   | Integer | optional |  `900`  |
| <a id="kicad_render-models"></a>models |  3D model libraries: targets of `@kicad_models` (one per library), or files under `<name>.3dshapes/` of a library of your own, with `<name>.3dshapes/` at the top of its Bazel package. Without them the images show no parts.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_render-pcb"></a>pcb |  The board (`kicad_pcb`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="kicad_render-width"></a>width |  The image width asked of KiCad, in pixels; at least 64.   | Integer | optional |  `1600`  |


<a id="kicad_sch_pdf"></a>

## kicad_sch_pdf

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_sch_pdf")

kicad_sch_pdf(<a href="#kicad_sch_pdf-name">name</a>, <a href="#kicad_sch_pdf-schematic">schematic</a>)
</pre>

A schematic as one PDF, a page per sheet, in KiCad's colors.

```starlark
kicad_sch_pdf(
    name = "sch_pdf",
    schematic = ":sch",
)
```

The output is `<name>.pdf` (or `<name>` when the name already ends in
`.pdf`). kicad-cli plots the schematic's staged project. The PDF's creation
date is set to `--@hdlf_rules_kicad//kicad:source_date_epoch` (default
1970-01-01; spec D2, no time stamps in outputs), so the same schematic
gives the same bytes.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_sch_pdf-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_sch_pdf-schematic"></a>schematic |  The schematic (`kicad_schematic`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_sch_render"></a>

## kicad_sch_render

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_sch_render")

kicad_sch_render(<a href="#kicad_sch_render-name">name</a>, <a href="#kicad_sch_render-dpi">dpi</a>, <a href="#kicad_sch_render-schematic">schematic</a>)
</pre>

A schematic's sheets as PNG images, one per sheet.

```starlark
kicad_sch_render(
    name = "sch_render",
    schematic = ":sch",
)
```

The output is the directory `<name>`, with `<root>.png` for the root
sheet and `<root>-<sheet name>.png` for each other sheet, in KiCad's
colors, with the drawing sheet and title block. kicad-cli plots each
sheet to SVG; a Go program built from source (oksvg and rasterx) draws
them. KiCad draws all text as strokes, so no font is read. The PNGs hold
no time stamp, so the same schematic gives the same bytes.

A pull request that changes a schematic attaches these images (AGENTS.md
rule 5).

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_sch_render-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_sch_render-dpi"></a>dpi |  Dots per inch. 150 makes an A4 sheet about 1750 by 1240 pixels.   | Integer | optional |  `150`  |
| <a id="kicad_sch_render-schematic"></a>schematic |  The schematic (`kicad_schematic`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_schematic"></a>

## kicad_schematic

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_schematic")

kicad_schematic(<a href="#kicad_schematic-name">name</a>, <a href="#kicad_schematic-deps">deps</a>, <a href="#kicad_schematic-srcs">srcs</a>, <a href="#kicad_schematic-project">project</a>, <a href="#kicad_schematic-root">root</a>)
</pre>

A KiCad schematic: the root sheet, its other sheets, and its libraries.

```starlark
kicad_schematic(
    name = "sch",
    root = "main.kicad_sch",
    srcs = ["power.kicad_sch"],
    deps = ["@kicad_libs//:standard"],
)
```

It runs no KiCad. It stages the files as a KiCad project in
`<name>_project/`: the sheets at their paths relative to the root's
directory, `<root name>.kicad_pro`, and a `sym-lib-table` and an
`fp-lib-table` whose paths are relative to the project. Every rule that
runs KiCad on the schematic reads `KicadSchematicInfo`.

Building the target checks that `srcs` holds exactly the sheets the root
references, directly or through other sheets. Otherwise the build fails
and names the sheet.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_schematic-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_schematic-deps"></a>deps |  Symbol and footprint libraries (`kicad_library`).   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_schematic-srcs"></a>srcs |  Every other sheet, in or below the root's directory.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_schematic-project"></a>project |  The project file (.kicad_pro). An empty one is used if not given.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="kicad_schematic-root"></a>root |  The root sheet.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_step"></a>

## kicad_step

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_step")

kicad_step(<a href="#kicad_step-name">name</a>, <a href="#kicad_step-copper">copper</a>, <a href="#kicad_step-models">models</a>, <a href="#kicad_step-pcb">pcb</a>)
</pre>

A board as a STEP model: `<name>.step`.

```starlark
kicad_step(
    name = "step",
    pcb = ":pcb",
)
```

The model holds the board body: its outline, thickness and holes, as
`<board>_PCB`. With `copper = True` it also holds the copper: tracks and
zones as `<board>_copper`, pads as `<board>_pad`, and vias as
`<board>_via`. With `models`, it also holds the parts whose footprints
name a model in those libraries:

```starlark
kicad_step(
    name = "step",
    models = [
        "@kicad_models//:LED_SMD",
        "@kicad_models//:Resistor_SMD",
    ],
    pcb = ":pcb",
)
```

Only the libraries listed are fetched (over BitTorrent; see
`@hdlf_rules_kicad//kicad:models.bzl`). With `models`, the build fails when a
part's model is not in them, and names the library to add. kicad-cli
writes the shells of copper and parts in a different order on every run;
the normalizer renumbers them canonically (issue #63), so the bytes are
stable.

The time stamp in the header is set to
`--@hdlf_rules_kicad//kicad:source_date_epoch` (default 1970-01-01), so the
same board gives the same bytes on the same platform. Across platforms
the geometry may differ in the last digits; rules_brep compares models
by tolerance.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_step-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_step-copper"></a>copper |  Export the copper too: tracks, vias, pads and zones.   | Boolean | optional |  `False`  |
| <a id="kicad_step-models"></a>models |  3D model libraries: targets of `@kicad_models` (one per library), or files under `<name>.3dshapes/` of a library of your own, with `<name>.3dshapes/` at the top of its Bazel package. Without them the model has no parts.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_step-pcb"></a>pcb |  The board (`kicad_pcb`).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |


<a id="kicad_toolchain"></a>

## kicad_toolchain

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_toolchain")

kicad_toolchain(<a href="#kicad_toolchain-name">name</a>, <a href="#kicad_toolchain-data">data</a>, <a href="#kicad_toolchain-fonts">fonts</a>, <a href="#kicad_toolchain-fonts_conf">fonts_conf</a>, <a href="#kicad_toolchain-kicad_cli">kicad_cli</a>, <a href="#kicad_toolchain-kicad_python">kicad_python</a>, <a href="#kicad_toolchain-version">version</a>)
</pre>

A KiCad toolchain, for the toolchain type `@hdlf_rules_kicad//kicad:toolchain_type`.

The `kicad` module extension makes one from the prebuilt KiCad. A user who
builds or fetches KiCad another way declares their own:

```starlark
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_toolchain")

kicad_toolchain(
    name = "my_kicad_impl",
    data = ["@my_kicad//:all_files"],
    fonts = ["@my_fonts//:ttf"],
    fonts_conf = "fonts.conf",
    kicad_cli = "@my_kicad//:bin/kicad-cli",
    kicad_python = "@my_kicad//:bin/python3",
    version = "9.0.9",
)

toolchain(
    name = "my_kicad",
    exec_compatible_with = ["@platforms//os:linux", "@platforms//cpu:x86_64"],
    target_settings = ["@hdlf_rules_kicad//kicad/toolchains:stub_off"],
    toolchain = ":my_kicad_impl",
    toolchain_type = "@hdlf_rules_kicad//kicad:toolchain_type",
)
```

Every action runs kicad-cli through `run_tool`, which gives it a private
home: `KICAD_CONFIG_HOME`, `KICAD_DOCUMENTS_HOME`, `KICAD_CACHE_HOME` and
the XDG directories all point inside the action (spec H3), and
`FONTCONFIG_FILE` names `fonts_conf`.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="kicad_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="kicad_toolchain-data"></a>data |  Every file kicad-cli reads: its libraries and data.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_toolchain-fonts"></a>fonts |  The font files that `fonts_conf` names.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |
| <a id="kicad_toolchain-fonts_conf"></a>fonts_conf |  A fontconfig file that names only `fonts` (spec H3: no host fonts).   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="kicad_toolchain-kicad_cli"></a>kicad_cli |  The kicad-cli executable.   | <a href="https://bazel.build/concepts/labels">Label</a> | required |  |
| <a id="kicad_toolchain-kicad_python"></a>kicad_python |  KiCad's own Python, which can import its `pcbnew` module. Optional; `kicad_autoroute` needs it, to export and import Specctra files.   | <a href="https://bazel.build/concepts/labels">Label</a> | optional |  `None`  |
| <a id="kicad_toolchain-version"></a>version |  The KiCad version kicad-cli reports, such as "9.0.9".   | String | required |  |


<a id="timestamp_scan_test"></a>

## timestamp_scan_test

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "timestamp_scan_test")

timestamp_scan_test(<a href="#timestamp_scan_test-name">name</a>, <a href="#timestamp_scan_test-srcs">srcs</a>, <a href="#timestamp_scan_test-expect">expect</a>, <a href="#timestamp_scan_test-sources">sources</a>)
</pre>

Checks that outputs hold no date or time but the epoch (spec D2).

```starlark
timestamp_scan_test(
    name = "timestamp_scan_test",
    srcs = [
        ":gerbers",
        ":netlist",
        ":sch_pdf",
    ],
    sources = [":sch"],
)
```

The test scans every file of `srcs`, and every file in a directory
output, for dates and times: `2026-10-29` or `2026/10/29` with an
optional time and zone (`2026-10-29T08:31:59.5+01:00`), PDF dates
(`D:20261029083159`) and ISO 8601 basic (`20261029T083159Z`). A number
next to other digits is not a date, so a PDF's cross-reference offsets
do not count.

Each date must be `--@hdlf_rules_kicad//kicad:source_date_epoch` (default
1970-01-01T00:00:00 UTC) in every part it has: the date, then the hour,
minute and second, with no zone, `Z` or a zero offset. A time out of
range never passes. A date without a time that is also in one of
`sources` passes as well: KiCad copies the date of a title block, which
the designer wrote, into the netlist. A tool's time stamp has a time, so
`sources` never lets one through.

The test prints every date that fails, with its file and line.

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="timestamp_scan_test-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="timestamp_scan_test-srcs"></a>srcs |  The outputs to scan: files, or rules whose outputs are files or directories.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | required |  |
| <a id="timestamp_scan_test-expect"></a>expect |  "clean", or "stamped" for this rule's own known-bad test: srcs must then have a date that is not the epoch.   | String | optional |  `"clean"`  |
| <a id="timestamp_scan_test-sources"></a>sources |  Design sources whose dates are allowed, such as the schematic (`kicad_schematic`) whose title blocks have a date.   | <a href="https://bazel.build/concepts/labels">List of labels</a> | optional |  `[]`  |


<a id="tool_toolchain"></a>

## tool_toolchain

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "tool_toolchain")

tool_toolchain(<a href="#tool_toolchain-name">name</a>, <a href="#tool_toolchain-tools">tools</a>)
</pre>

A toolchain that offers tools by name, for `run_tool`.

Example, a toolchain that offers a user's own build of kicad-cli for the
swap test or a custom rule. For the KiCad toolchain type, `kicad_toolchain`
also brings KiCad's data, fonts and environment:

```starlark
tool_toolchain(
    name = "my_kicad_impl",
    tools = {"//third_party/kicad:kicad_cli": "kicad_cli"},
)

toolchain(
    name = "my_kicad",
    # So that swap_test can put the stub in its place.
    target_settings = ["@hdlf_rules_kicad//kicad/toolchains:stub_off"],
    toolchain = ":my_kicad_impl",
    toolchain_type = "//my:toolchain_type",
)
```

**ATTRIBUTES**


| Name  | Description | Type | Mandatory | Default |
| :------------- | :------------- | :------------- | :------------- | :------------- |
| <a id="tool_toolchain-name"></a>name |  A unique name for this target.   | <a href="https://bazel.build/concepts/labels#target-names">Name</a> | required |  |
| <a id="tool_toolchain-tools"></a>tools |  Executable targets, each mapped to the name rules use for it.   | <a href="https://bazel.build/rules/lib/core/dict">Dictionary: Label -> String</a> | required |  |


<a id="FreeroutingToolchainInfo"></a>

## FreeroutingToolchainInfo

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "FreeroutingToolchainInfo")

FreeroutingToolchainInfo(<a href="#FreeroutingToolchainInfo-jar">jar</a>, <a href="#FreeroutingToolchainInfo-version">version</a>)
</pre>

What a Freerouting toolchain offers beyond its `java` tool.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="FreeroutingToolchainInfo-jar"></a>jar |  File: Freerouting's jar, which `java -jar` runs.    |
| <a id="FreeroutingToolchainInfo-version"></a>version |  string: Freerouting's version, such as "2.5.0".    |


<a id="GoldenInfo"></a>

## GoldenInfo

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "GoldenInfo")

GoldenInfo(<a href="#GoldenInfo-built">built</a>, <a href="#GoldenInfo-golden">golden</a>)
</pre>

A golden file and the built file that must equal it.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="GoldenInfo-built"></a>built |  File: the built file.    |
| <a id="GoldenInfo-golden"></a>golden |  File: the golden file, a source file of the main repository.    |


<a id="KicadLibraryInfo"></a>

## KicadLibraryInfo

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "KicadLibraryInfo")

KicadLibraryInfo(<a href="#KicadLibraryInfo-symbols">symbols</a>, <a href="#KicadLibraryInfo-footprints">footprints</a>, <a href="#KicadLibraryInfo-files">files</a>)
</pre>

Symbol and footprint libraries, by the nickname KiCad uses for each.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="KicadLibraryInfo-symbols"></a>symbols |  dict: nickname to the `.kicad_sym` File.    |
| <a id="KicadLibraryInfo-footprints"></a>footprints |  dict: nickname to the path of its `.pretty` directory, relative to the execution root.    |
| <a id="KicadLibraryInfo-files"></a>files |  depset of every file of the libraries.    |


<a id="KicadPcbInfo"></a>

## KicadPcbInfo

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "KicadPcbInfo")

KicadPcbInfo(<a href="#KicadPcbInfo-board">board</a>, <a href="#KicadPcbInfo-schematic">schematic</a>, <a href="#KicadPcbInfo-netlist">netlist</a>, <a href="#KicadPcbInfo-design_rules">design_rules</a>, <a href="#KicadPcbInfo-project">project</a>, <a href="#KicadPcbInfo-project_dir">project_dir</a>, <a href="#KicadPcbInfo-library">library</a>, <a href="#KicadPcbInfo-files">files</a>)
</pre>

A board, staged as a KiCad project with its schematic.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="KicadPcbInfo-board"></a>board |  File: the board, in the project directory. Its name is the schematic's root name (<root>.kicad_pcb), or with a netlist the board's own.    |
| <a id="KicadPcbInfo-schematic"></a>schematic |  KicadSchematicInfo or None: the schematic the board follows, staged in the board's project directory, next to the board.    |
| <a id="KicadPcbInfo-netlist"></a>netlist |  File or None: the netlist the board follows, when there is no schematic; staged as <board name>.net.    |
| <a id="KicadPcbInfo-design_rules"></a>design_rules |  File or None: the design rules, staged with the same name as `board` (<root>.kicad_dru, or with a netlist <board name>.kicad_dru).    |
| <a id="KicadPcbInfo-project"></a>project |  File: the project file.    |
| <a id="KicadPcbInfo-project_dir"></a>project_dir |  string: the project directory, relative to the execution root.    |
| <a id="KicadPcbInfo-library"></a>library |  KicadLibraryInfo: the libraries the tables list.    |
| <a id="KicadPcbInfo-files"></a>files |  depset of File: every file KiCad reads for this board, libraries included.    |


<a id="KicadSchematicInfo"></a>

## KicadSchematicInfo

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "KicadSchematicInfo")

KicadSchematicInfo(<a href="#KicadSchematicInfo-root">root</a>, <a href="#KicadSchematicInfo-sheets">sheets</a>, <a href="#KicadSchematicInfo-project">project</a>, <a href="#KicadSchematicInfo-project_dir">project_dir</a>, <a href="#KicadSchematicInfo-library">library</a>, <a href="#KicadSchematicInfo-files">files</a>)
</pre>

A schematic, staged as a KiCad project.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="KicadSchematicInfo-root"></a>root |  File: the root sheet, in the project directory.    |
| <a id="KicadSchematicInfo-sheets"></a>sheets |  list of File: the other sheets, in the project directory.    |
| <a id="KicadSchematicInfo-project"></a>project |  File: the project file, <root name>.kicad_pro.    |
| <a id="KicadSchematicInfo-project_dir"></a>project_dir |  string: the project directory, relative to the execution root.    |
| <a id="KicadSchematicInfo-library"></a>library |  KicadLibraryInfo: the libraries the tables list.    |
| <a id="KicadSchematicInfo-files"></a>files |  depset of File: every file KiCad reads for this schematic, libraries included.    |


<a id="KicadToolchainInfo"></a>

## KicadToolchainInfo

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "KicadToolchainInfo")

KicadToolchainInfo(<a href="#KicadToolchainInfo-version">version</a>, <a href="#KicadToolchainInfo-major">major</a>)
</pre>

What a KiCad toolchain offers beyond the `kicad_cli` tool.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="KicadToolchainInfo-version"></a>version |  The KiCad version kicad-cli reports, such as "9.0.9".    |
| <a id="KicadToolchainInfo-major"></a>major |  The major version as a string, such as "9". KiCad's library variables are named after it (KICAD9_SYMBOL_DIR).    |


<a id="NormalizeToolchainInfo"></a>

## NormalizeToolchainInfo

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "NormalizeToolchainInfo")

NormalizeToolchainInfo(<a href="#NormalizeToolchainInfo-epoch">epoch</a>)
</pre>

What the normalize toolchain offers beyond the `normalize` tool.

**FIELDS**

| Name  | Description |
| :------------- | :------------- |
| <a id="NormalizeToolchainInfo-epoch"></a>epoch |  int: the time every time stamp becomes, in seconds since 1970 UTC.    |


<a id="determinism_test"></a>

## determinism_test

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "determinism_test")

determinism_test(<a href="#determinism_test-name">name</a>, <a href="#determinism_test-target">target</a>, <a href="#determinism_test-kwargs">**kwargs</a>)
</pre>

Checks that two builds of `target` give byte-identical outputs.

The target is built twice in one build, under two configurations that
differ only in a setting no rule reads, so every action runs twice.
The test compares the SHA-256 of every output file, directories walked,
and fails on any difference (spec D1).

Two runs in the same second can hide a time stamp with a one-second
resolution, so pair this with a header scan where a format has one. CI
also builds every determinism_test target in two fresh output bases and
compares the results.

Example:

```starlark
determinism_test(
    name = "gerbers_determinism_test",
    target = ":gerbers",
)
```


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="determinism_test-name"></a>name |  the test's name.   |  none |
| <a id="determinism_test-target"></a>target |  the target whose outputs must not change between builds.   |  none |
| <a id="determinism_test-kwargs"></a>kwargs |  common test attributes, such as `size` and `tags`.   |  none |


<a id="golden_test"></a>

## golden_test

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "golden_test")

golden_test(<a href="#golden_test-name">name</a>, <a href="#golden_test-src">src</a>, <a href="#golden_test-golden">golden</a>, <a href="#golden_test-visibility">visibility</a>, <a href="#golden_test-kwargs">**kwargs</a>)
</pre>

Checks that a built file equals a checked-in golden file, byte for byte.

```starlark
golden_test(
    name = "bom_test",
    size = "small",
    src = ":bom",
    golden = "expected_bom.csv",
)
```

When the files differ, the test prints the first line that differs and
fails. If the change is intended, `bazel run //:update_goldens` (an
`update_goldens` target that lists this test) writes the built file
over the golden file.

The test is visible to the module's root package, where
`//:update_goldens` lists it, unless `visibility` says otherwise.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="golden_test-name"></a>name |  the test's name.   |  none |
| <a id="golden_test-src"></a>src |  the built file.   |  none |
| <a id="golden_test-golden"></a>golden |  the golden file, a checked-in file of this repository.   |  none |
| <a id="golden_test-visibility"></a>visibility |  the test's visibility; default `["//:__pkg__"]`.   |  `None` |
| <a id="golden_test-kwargs"></a>kwargs |  common test attributes, such as `size` and `tags`.   |  none |


<a id="kicad_autoroute"></a>

## kicad_autoroute

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_autoroute")

kicad_autoroute(<a href="#kicad_autoroute-name">name</a>, <a href="#kicad_autoroute-pcb">pcb</a>, <a href="#kicad_autoroute-router">router</a>, <a href="#kicad_autoroute-allow_unrouted">allow_unrouted</a>, <a href="#kicad_autoroute-max_passes">max_passes</a>, <a href="#kicad_autoroute-ses">ses</a>, <a href="#kicad_autoroute-krt_args">krt_args</a>, <a href="#kicad_autoroute-kwargs">**kwargs</a>)
</pre>

A board's copper, routed by Freerouting or by KiCadRoutingTools.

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


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="kicad_autoroute-name"></a>name |  The target's name; the output is `<name>.kicad_pcb`.   |  none |
| <a id="kicad_autoroute-pcb"></a>pcb |  The board to route (`kicad_pcb`): its footprints placed and their pads on nets. Copper it has already stays, and the router routes around it.   |  none |
| <a id="kicad_autoroute-router"></a>router |  `"freerouting"` (the default) or `"krt"`, KiCadRoutingTools.   |  `"freerouting"` |
| <a id="kicad_autoroute-allow_unrouted"></a>allow_unrouted |  Write the board even when connections are left unrouted.   |  `False` |
| <a id="kicad_autoroute-max_passes"></a>max_passes |  Freerouting only: its most routing passes; 0 or unset keeps Freerouting's own default.   |  `None` |
| <a id="kicad_autoroute-ses"></a>ses |  Freerouting only: a committed Freerouting session (`.ses`) to import instead of routing. It must have been routed for the board's current placement. See "A committed route".   |  `None` |
| <a id="kicad_autoroute-krt_args"></a>krt_args |  KiCadRoutingTools only: more options for its `route.py`.   |  `None` |
| <a id="kicad_autoroute-kwargs"></a>kwargs |  The attributes every rule has, such as `tags` and `visibility`.   |  none |


<a id="kicad_drc_test"></a>

## kicad_drc_test

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_drc_test")

kicad_drc_test(<a href="#kicad_drc_test-name">name</a>, <a href="#kicad_drc_test-pcb">pcb</a>, <a href="#kicad_drc_test-expect">expect</a>, <a href="#kicad_drc_test-kwargs">**kwargs</a>)
</pre>

Fails if KiCad's design rules check finds a violation.

The check covers the board's design rules, unconnected items and, when
the board follows a schematic, schematic parity. It makes
`<name>_report`, the DRC report (`kicad_drc_report`), and a test that
prints a summary of it and keeps it among the test's outputs.

```starlark
kicad_drc_test(
    name = "drc_test",
    pcb = ":pcb",
)
```


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="kicad_drc_test-name"></a>name |  the test's name.   |  none |
| <a id="kicad_drc_test-pcb"></a>pcb |  the board (`kicad_pcb`).   |  none |
| <a id="kicad_drc_test-expect"></a>expect |  empty for a board that must be clean. For a known-bad board (spec T3), a violation type, such as `clearance`: the test then passes only if the report has violations of that type and of no other. `design_rules_not_loaded` is the type of a rule file that KiCad did not read.   |  `""` |
| <a id="kicad_drc_test-kwargs"></a>kwargs |  common test attributes, such as `size` and `tags`.   |  none |


<a id="kicad_erc_test"></a>

## kicad_erc_test

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "kicad_erc_test")

kicad_erc_test(<a href="#kicad_erc_test-name">name</a>, <a href="#kicad_erc_test-schematic">schematic</a>, <a href="#kicad_erc_test-expect">expect</a>, <a href="#kicad_erc_test-kwargs">**kwargs</a>)
</pre>

Fails if KiCad's electrical rules check finds a violation.

It makes `<name>_report`, the ERC report (`kicad_erc_report`), and a
test that prints a summary of it and keeps it among the test's outputs
(`bazel-testlogs/<package>/<name>/test.outputs/`).

```starlark
kicad_erc_test(
    name = "erc_test",
    schematic = ":sch",
)
```


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="kicad_erc_test-name"></a>name |  the test's name.   |  none |
| <a id="kicad_erc_test-schematic"></a>schematic |  the schematic (`kicad_schematic`).   |  none |
| <a id="kicad_erc_test-expect"></a>expect |  empty for a schematic that must be clean. For a known-bad schematic (spec T3), a violation type, such as `pin_not_connected`: the test then passes only if the report has violations of that type and of no other.   |  `""` |
| <a id="kicad_erc_test-kwargs"></a>kwargs |  common test attributes, such as `size` and `tags`.   |  none |


<a id="lib_table_test"></a>

## lib_table_test

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "lib_table_test")

lib_table_test(<a href="#lib_table_test-name">name</a>, <a href="#lib_table_test-tables">tables</a>, <a href="#lib_table_test-expect">expect</a>, <a href="#lib_table_test-kwargs">**kwargs</a>)
</pre>

Fails if a library table names a path on the host (spec H4).

Every library URI in the `sym-lib-table` and `fp-lib-table` outputs of
`tables` must start with `${KIPRJMOD}/` and name no other variable. An
absolute path, a home-relative path or a variable such as
`${KICAD9_SYMBOL_DIR}` fails the test.

```starlark
lib_table_test(
    name = "tables_test",
    tables = [":tables"],
)
```


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="lib_table_test-name"></a>name |  the test's name.   |  none |
| <a id="lib_table_test-tables"></a>tables |  targets whose table outputs are checked.   |  none |
| <a id="lib_table_test-expect"></a>expect |  "clean": every table must pass. "host": some table must fail; for a known-bad fixture that proves the check works (spec T3).   |  `"clean"` |
| <a id="lib_table_test-kwargs"></a>kwargs |  common test attributes, such as `size` and `tags`.   |  none |


<a id="swap_test"></a>

## swap_test

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "swap_test")

swap_test(<a href="#swap_test-name">name</a>, <a href="#swap_test-targets">targets</a>, <a href="#swap_test-kwargs">**kwargs</a>)
</pre>

Builds targets with every tool swapped for a stub, and checks them.

The targets are built with `--@hdlf_rules_kicad//kicad/toolchains:use_stub`,
so each tool toolchain that honors the flag resolves to the stub tool.
The stub writes a record into every output, files and directories
alike. The test fails if any output file of the targets lacks the
record: some action made it without a toolchain tool.

Example:

```starlark
swap_test(
    name = "swap_test",
    targets = [":gerbers", ":bom"],
)
```


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="swap_test-name"></a>name |  the test's name.   |  none |
| <a id="swap_test-targets"></a>targets |  targets whose outputs must all come from the stub.   |  none |
| <a id="swap_test-kwargs"></a>kwargs |  common test attributes, such as `size` and `tags`.   |  none |


<a id="update_goldens"></a>

## update_goldens

<pre>
load("@hdlf_rules_kicad//kicad:defs.bzl", "update_goldens")

update_goldens(<a href="#update_goldens-name">name</a>, <a href="#update_goldens-tests">tests</a>, <a href="#update_goldens-kwargs">**kwargs</a>)
</pre>

Writes the built files of golden tests over their golden files.

```starlark
update_goldens(
    name = "update_goldens",
    tests = [
        "//e2e/bom:bom_test",
        "//e2e/pos:pos_test",
    ],
)
```

Run it with `bazel run //:update_goldens` in the module's directory.
It builds the files the tests compare, then copies each one that
differs over its golden file and names it. Commit the result with the
reason for the change.

It fails, before writing anything, if a `golden_test` in the module's
BUILD files is missing from `tests`: an update then covers every golden
file. The scan reads every `golden_test(...)` call written in a BUILD
file of the module, whatever its layout. A `golden_test` made inside a
macro of yours is not seen by it, so list that one by hand. The scan
skips the directories that `.bazelignore` names and those of a nested
module or repository (with its own `MODULE.bazel`, `REPO.bazel` or
`WORKSPACE`), which has its own `update_goldens`.

The target is `testonly`, since it depends on tests; `bazel run` runs
it all the same.


**PARAMETERS**


| Name  | Description | Default Value |
| :------------- | :------------- | :------------- |
| <a id="update_goldens-name"></a>name |  the target's name.   |  none |
| <a id="update_goldens-tests"></a>tests |  every `golden_test` of the module.   |  none |
| <a id="update_goldens-kwargs"></a>kwargs |  common attributes, such as `tags`.   |  none |


