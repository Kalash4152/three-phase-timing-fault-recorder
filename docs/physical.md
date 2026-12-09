# Physical implementation

This repository packages a prehardened digital SKY130A macro using Tiny Tapeout's supported custom GDS action. The signed-off macro is 334.88 × 225.76 micrometres, with the 2×2 SKY130A digital pin/power template and a 40 ns clock. The three SystemVerilog source files, GDS, LEF and powered netlist are pinned in [the release manifest](../layout/release.sha256).

The local implementation used LibreLane 3.0.17, OpenROAD `dcf36133a369abc8f3c5e5738cd4d82e4903c0e0`, Open PDKs `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`, and the Tiny Tapeout SKY template at `9b7c4c5441c83268b3e53596b471a4e92a3e2ab5`. Closure included native design/timing repair, two targeted data-driver sizing passes, and balanced clock-leaf and parent driver splits before detailed routing. The local reference and this fresh GDS have identical geometry, hierarchy and GDS records excluding creation/modification dates. The prehardened artifact published by the workflow is the authoritative candidate. Rebuilding with the stock template is a separate experiment and requires a new physical review before it could replace this file.

| Local signoff evidence | Result |
| --- | --- |
| Nine extracted RC/PVT corners | Zero setup, hold, transition, capacitance or fanout violations, with no unconstrained endpoint diagnostics |
| Timing margins | Worst setup +4.064539 ns, worst hold +0.092886 ns, and 0.004644 ns margin to the 0.750 ns transition limit |
| Physical checks | Zero router and Magic DRC errors, zero final antenna violations, unique Netgen LVS against the powered netlist extracted from GDS |
| Structural and logical equivalence | 331 matched register boundaries and all primary outputs across the three physical variant comparisons |
| Native Tiny Tapeout prechecks | 19/19 on the exact GDS with support tools `26158c437c3916b7ff96c5c00bd189e244c45b52` and their pinned precheck PDK |

Standard-cell area is 39,362.8 square micrometres. Nominal OpenSTA power is 0.673 mW at TT, 1.80 V, 25 °C and 25 MHz under default activity assumptions. External asynchronous input characterization, package-level power and returned-silicon measurements remain open. [Tiny Tapeout custom GDS action](https://github.com/TinyTapeout/tt-gds-action/tree/c3bc88b5690120c76e1dbd802544452cd36fa40c/custom_gds)
