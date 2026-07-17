# xbar

Generic NxM arbitrating crossbar with a valid/ready (AXI-style) handshake and
destination-based routing. Used as the switch block inside a mesh router (see
`rtl/router/`).

Split into two files along a control/datapath boundary — this split is a
deliberate design pattern for the router blocks in this repo: keep
arbitration (control) and data movement (datapath) in separate modules so
neither one carries logic it doesn't need.

## switch_allocator.sv — control

Per-output arbitration only. For each output `o`, a `rr_arb_tree` instance
round-robins among the inputs requesting it (`req_i[o][i]`), producing:
- `gnt_o[i]` — OR-reduced grant, per input, across all outputs
- `idx_o[o]` — winning input index for output `o` (used by `xbar.sv` as the
  data mux select)

`rr_arb_tree` here is instantiated with `DataWidth(1)` — it only ever
arbitrates 1-bit request/grant vectors, no payload data passes through it.
Each output's arbiter holds real state (its round-robin pointer), which is
why this is one instance per output rather than a single loop-based module
(contrast with `route_compute`, which is stateless per-lane and doesn't need
that split).

## xbar.sv — datapath

Builds the per-output request matrix (`req_i[o][i] = in_valid_i[i] &&
in_dest_i[i]==o`), instantiates `switch_allocator`, and does the actual data
movement: `out_data_o[o] = in_data_i[idx_o[o]]`, a plain combinational mux
driven by the winning index. No arbitration logic lives here — if `xbar.sv`
needs to change, it should only ever be about *what data goes where*, never
*who wins*.

`in_dest_i[i]` is meant to be driven by `route_compute`'s `port_o` in a full
router (see `rtl/router/README.md` for the port encoding: N=0, S=1, E=2,
W=3, Local=4).

## Parameters

| Param       | Meaning                                              |
|-------------|-------------------------------------------------------|
| `NumIn`     | number of input ports                                 |
| `NumOut`    | number of output ports                                |
| `DataWidth` | payload width in bits                                  |
| `DestWidth` | dependent, `clog2(NumOut)` — width of `in_dest_i`      |
| `IdxWidth`  | dependent, `clog2(NumIn)` — width of the winning index |
