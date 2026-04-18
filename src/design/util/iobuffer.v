// iobuffer.v
// Tristate I/O buffer for a bidirectional pin.
//
// Ports:
//   io  - Bidirectional pad signal (connect to top-level inout port)
//   o   - Output: reflects the current value read from the pad
//   i   - Input:  value to drive onto the pad when oe == 1
//   oe  - Tristate enable: 1 = drive mode, 0 = high-Z (read mode)

module iobuffer (
    inout  wire io, // Bidirectional pad
    (* mark_debug = "true" *) output wire o,  // Sampled value from pad
    (* mark_debug = "true" *) input  wire i,  // Value to drive onto pad
    (* mark_debug = "true" *) input  wire oe   // Tristate enable: 1 = drive mode, 0 = high-Z (read mode)
);

    // Drive the pad
    assign io = oe ? i : 1'bz;

    // Always sample the pad value
    assign o = io;

endmodule
