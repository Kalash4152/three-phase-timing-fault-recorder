# Three-phase timing fault recorder

A 25 MHz recorder for timing faults on three conditioned digital phase inputs. It learns a healthy A–B–C sequence, freezes the first fault, and exposes a 32-byte event record through the Tiny Tapeout parallel interface. The project occupies four digital tiles in a 2×2 SKY130A macro. It is prepared for TTSKY27a engineering review.

- [Datasheet, pins and readout](docs/info.md)
- [Record format and decoder](docs/record-format.md)
- [Simulation and layout verification](docs/verification.md)
- [Physical implementation provenance](docs/physical.md)
- [License and upstream notices](LICENSE)

The GDS workflow packages the exact layout that passed local physical signoff. The powered netlist and LEF are checked against the same release manifest. This repository records an engineering candidate before fabrication and returned-chip testing.
