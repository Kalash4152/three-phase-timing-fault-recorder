# Verification

The cocotb suite drives the Tiny Tapeout wrapper pins at a 25 MHz test clock. Nine frozen vectors cover healthy 1 kHz and 50 Hz operation, delayed and missing B, sequence reversal, coincidence, startup silence, silence after learning, and timer priority at deadline equality. It checks publication at the expected reference tick, every byte of all seven records, two no-record windows, direction bits, re-arm clearing and read-pointer saturation. The suite uses the same vectors and expectations for RTL and the powered netlist. Functional cell models provide logic-level simulation. The extracted physical timing results are documented separately.

## Run the RTL test

Install Icarus Verilog and make, and create a Python virtual environment.

```bash
python3 -m venv .venv
. .venv/bin/activate
pip install -r test/requirements.txt
make -C test
python -m cocotb_tools.check_results test/results.xml
```

## Run the exact powered-netlist test

Use the SKY130A PDK at Open PDKs revision `0536d02d875c8f67dd7cca3902ac457e62f20005`, also used by native precheck. Set `PDK_ROOT` to the directory containing `sky130A`.

```bash
sha256sum --strict -c layout/release.sha256
cp layout/tt_um_kalash4152_tpfr.v test/gate_level_netlist.v
GATES=yes make -C test
python -m cocotb_tools.check_results test/results.xml
```

The `gds` workflow uses Tiny Tapeout's custom GDS packager and native precheck. The gate job compares the downloaded GDS, LEF and powered netlist byte for byte before using the official SKY functional-model and Icarus setup. It pins the model revision explicitly because the prehardened artifact records a PDK name without a version. The separate `docs` workflow builds the official PDF datasheet.
