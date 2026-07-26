package router_pkg;

    localparam int unsigned DataWidth = 8;
    localparam int unsigned NodeAddrWidth = 4;

    typedef enum logic [1:0] {
        HEAD,
        BODY,
        TAIL,
        HEAD_TAIL
    } flit_type_e;

    typedef struct packed {
        flit_type_e _type;
        logic [NodeAddrWidth-1:0] dest;
        logic [DataWidth-1:0] data;
    }  flit_t;

endpackage
