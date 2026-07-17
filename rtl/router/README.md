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
