# tb

Testbenches for `rtl/`. Each block gets its own directory with a filelist
(relative `-F` include of the corresponding `rtl/<block>/filelist.f`, plus
its own `_tb.sv`) so it can be built and run standalone. Directories with a
single testbench use a bare `filelist.f`; directories with more than one
target (e.g. `tb/router`, which covers `route_compute`, `flit_ctrl`, and
`output_lock`) name each filelist after its testbench instead
(`route_compute_tb.f`, `flit_ctrl_tb.f`, `output_lock_tb.f`), since Verilator
needs an unambiguous top module per run.

| Directory   | Testbench                | Covers                                                        |
|-------------|---------------------------|----------------------------------------------------------------|
| `tb/arb`    | `rr_arb_tree_tb.sv`       | Round-robin arbiter                                             |
| `tb/fifo`   | `cva6_fifo_v3_tb.sv`      | CVA6 FIFO queue                                                  |
| `tb/xbar`   | `xbar_tb.sv`              | Crossbar: single route, parallel disjoint outputs, contention, back-pressure lock-in |
| `tb/router` | `route_compute_tb.sv`     | XY dimension-order route compute: local/east/west/north/south, per-lane independence |
| `tb/router` | `flit_ctrl_tb.sv`         | Per-input wormhole flit control: HEAD latch, BODY/TAIL hold, release, bubble handling |
| `tb/router` | `output_lock_tb.sv`       | Per-output ownership lock: FREE passthrough, hold/mask, acquire, release, non-owner-transfer guard, HEAD_TAIL no-lock |

## Running with Verilator

From inside the testbench's own directory:

```sh
cd tb/<block>
../../scripts/verilator/sim.sh <filelist> <top_module_name>
```

e.g. `cd tb/xbar && ../../scripts/verilator/sim.sh filelist.f xbar_tb`, or for
a directory with multiple targets: `cd tb/router && ../../scripts/verilator/sim.sh route_compute_tb.f route_compute_tb`,
`../../scripts/verilator/sim.sh flit_ctrl_tb.f flit_ctrl_tb`, and
`../../scripts/verilator/sim.sh output_lock_tb.f output_lock_tb`.

This builds with `--binary --trace`, runs the simulation, and writes
`waves.vcd`. Tests are self-checking (`$fatal` on the first mismatch,
`$display "All tests PASSED"` on success) — check the exit rather than
eyeballing waveforms unless something actually fails.

Lint-only (no run) is `scripts/verilator/lint.sh filelist.f <top_module>`.
`route_compute.sv`/`route_compute_tb.sv` (and other blocks) should also be
clean under `verible-verilog-lint --rules_config=.rules.verible_lint` before
Verilator — Verible catches style/naming issues Verilator won't, and
Verilator's `--Wall` catches width/elaboration issues Verible won't (it
doesn't elaborate). Run both.

Xcelium (`filelist_xrun.f`) is also available for `arb` and `fifo` — see
`rtl/xbar/README.md`/`rtl/router/README.md` for block-level design notes.
