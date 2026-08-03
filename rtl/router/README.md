# router

Building blocks for a 2D mesh router (part of the longer-term M3D NoC work).

## route_compute.sv

Combinational route computation for one router node. For each of the `NumIn`
input ports, compares the packet's destination coordinates against this
router's own grid position and produces an output port index using X-first
dimension-order (XY) routing: correct X (East/West) before Y (North/South),
and only Local once both coordinates match.

Port index encoding (fixed, matches `xbar`'s `DestWidth`/`in_dest_i`):

| Port  | Index |
|-------|-------|
| North | 0     |
| South | 1     |
| East  | 2     |
| West  | 3     |
| Local | 4     |

`port_o` plugs directly into `xbar`'s `in_dest_i`, one router per grid node.

### MyX / MyY have no default value — on purpose

`MyX` and `MyY` are the router's position in the grid and are meaningless
without it. There is no sane default (e.g. defaulting both to `0` would
silently make every uninstantiated-with-position router think it's node
(0,0), and misroute without any error). Every instantiation must override
both explicitly; elaboration should fail if it doesn't. Don't add default
values to "fix" an elaboration error here — that error is the intended
guardrail.

Mesh-only for now (XY routing deadlocks on torus wraparound links without
virtual channels / a dateline mechanism) — torus support is deliberately
deferred.

## output_lock.sv

Per-output ownership lock, sitting between `flit_ctrl` and `switch_allocator`.
Without it, `switch_allocator`'s round-robin would re-arbitrate fairly every
cycle, so two packets contending for the same output could get flit-interleaved
mid-packet — there's no VC tag on the wire to disambiguate them, which breaks
wormhole framing. This is what VC allocation degenerates into with a single
VC: not "nothing," a 1-bit FREE/OWNED register.

A `HEAD` winning arbitration (`xfer_i` asserted while `type_i[idx_i] == HEAD`)
claims ownership; only that same owner's own `TAIL` grant
(`idx_i == owner_idx_q && type_i[owner_idx_q] == TAIL`) releases it. While
OWNED, `masked_req_o` gates out every non-owner's request so
`switch_allocator` can't grant them.

`HEAD_TAIL` (single-flit packets) intentionally does **not** acquire the
lock — the acquire condition only matches plain `HEAD`. A single-flit packet
completes in the same cycle it starts, so there's nothing left to protect
afterward; not acquiring is equivalent to acquiring and immediately
releasing. Covered by `test_head_tail_no_lock` in `output_lock_tb.sv`.
