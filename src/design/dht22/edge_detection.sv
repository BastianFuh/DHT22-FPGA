// Detects rising and falling edges of a signal.

module edge_detection (
    input  logic dht22_signal,
    input  logic clk,
    input  logic arstn,
    output logic pos_edge,
    output logic neg_edge,
    output logic any_edge
);

 logic synced_signal;
 logic prev_signal;

  // Two-stage synchronizer to prevent metastability on async input
  always_ff @(posedge clk) begin
    if (!arstn) begin
      synced_signal <= 0;
      prev_signal   <= 0;
    end else begin
      synced_signal <= dht22_signal;   // Stage 1: synchronize
      prev_signal   <= synced_signal;  // Stage 2: edge detection
    end
  end

  assign pos_edge = synced_signal & ~prev_signal;  // Rising edge
  assign neg_edge = ~synced_signal & prev_signal;  // Falling edge
  assign any_edge = synced_signal ^ prev_signal;   // Any edge

endmodule

