

module dht22 (
    input logic clk,
    input logic arstn,
    input logic  dht22_signal,
    output logic dht22_oe,

    // -------------------------------------------------------------------
    // AXI4-Lite slave interface
    // -------------------------------------------------------------------
    input  logic        S_AXI_ACLK,
    input  logic        S_AXI_ARESETN,

    // Write address channel
    input  logic [3:0]  S_AXI_AWADDR,
    input  logic [2:0]  S_AXI_AWPROT,
    input  logic        S_AXI_AWVALID,
    output logic        S_AXI_AWREADY,

    // Write data channel
    input  logic [31:0] S_AXI_WDATA,
    input  logic [ 3:0] S_AXI_WSTRB,
    input  logic        S_AXI_WVALID,
    output logic        S_AXI_WREADY,

    // Write response channel
    output logic [1:0]  S_AXI_BRESP,
    output logic        S_AXI_BVALID,
    input  logic        S_AXI_BREADY,

    // Read address channel
    input  logic [3:0]  S_AXI_ARADDR,
    input  logic [2:0]  S_AXI_ARPROT,
    input  logic        S_AXI_ARVALID,
    output logic        S_AXI_ARREADY,

    // Read data channel
    output logic [31:0] S_AXI_RDATA,
    output logic [1:0]  S_AXI_RRESP,
    output logic        S_AXI_RVALID,
    input  logic        S_AXI_RREADY
);

  logic pos_edge, neg_edge, any_edge;

  edge_detection u_edge_detection (
      .dht22_signal(dht22_signal),
      .clk(clk),
      .arstn(arstn),
      .pos_edge(pos_edge),
      .neg_edge(neg_edge),
      .any_edge(any_edge)
  );

  logic rst_cnt, en_cnt;
  logic [31:0] current_count, previous_count;

  edge_count u_edge_count (
      .clk(clk),
      .arstn(arstn),
      .rst_cnt(rst_cnt || any_edge),
      .en_cnt(en_cnt),
      .current_count(current_count),
      .previous_count(previous_count)
  );

  logic en_bit_detector, bit_detector_full;
  logic [15:0] detector_humidity;
  logic [15:0] detector_temperature;
  logic [7:0] detector_checksum;

  bit_detector u_bit_detector (
      .clk(clk),
      .arstn(arstn),
      .reg_rst(rst_cnt),
      .detect(neg_edge_reg),
      .previous_cnt(previous_count),
      .enabled(en_bit_detector),
      .humidity(detector_humidity),
      .temperature(detector_temperature),
      .checksum(detector_checksum),
      .full(bit_detector_full)
  );

  logic en_controller, valid_data, signal_oe;

  assign dht22_oe = signal_oe;

  axi_interconnect u_axi_interconnect (
      .humidity   ({16'b0, detector_humidity}),
      .temperature({16'b0, detector_temperature}),
      .checksum   ({24'b0, detector_checksum}),
      .data_valid (valid_data),

      .S_AXI_ACLK   (S_AXI_ACLK),
      .S_AXI_ARESETN(S_AXI_ARESETN),

      .S_AXI_AWADDR (S_AXI_AWADDR),
      .S_AXI_AWPROT (S_AXI_AWPROT),
      .S_AXI_AWVALID(S_AXI_AWVALID),
      .S_AXI_AWREADY(S_AXI_AWREADY),

      .S_AXI_WDATA (S_AXI_WDATA),
      .S_AXI_WSTRB (S_AXI_WSTRB),
      .S_AXI_WVALID(S_AXI_WVALID),
      .S_AXI_WREADY(S_AXI_WREADY),

      .S_AXI_BRESP (S_AXI_BRESP),
      .S_AXI_BVALID(S_AXI_BVALID),
      .S_AXI_BREADY(S_AXI_BREADY),

      .S_AXI_ARADDR (S_AXI_ARADDR),
      .S_AXI_ARPROT (S_AXI_ARPROT),
      .S_AXI_ARVALID(S_AXI_ARVALID),
      .S_AXI_ARREADY(S_AXI_ARREADY),

      .S_AXI_RDATA (S_AXI_RDATA),
      .S_AXI_RRESP (S_AXI_RRESP),
      .S_AXI_RVALID(S_AXI_RVALID),
      .S_AXI_RREADY(S_AXI_RREADY),

      .enable(en_controller)
  );

  dht22_controller u_controller (
      .clk(clk),
      .arstn(arstn),
      .en(en_controller),
      .pos_edge(pos_edge_reg),
      .neg_edge(neg_edge_reg),
      .recv_full(bit_detector_full),
      .cur_cnt(current_count),
      .prev_cnt(previous_count),
      .edge_cnt_en(en_cnt),
      .bit_detector_en(en_bit_detector),
      .valid_data(valid_data),
      .rst(rst_cnt),
      .signal_oe(signal_oe)
  );


  logic pos_edge_reg, neg_edge_reg, neg_edge_reg_2;

  always_ff @(posedge clk or negedge arstn) begin
    if (!arstn) begin
      pos_edge_reg <= 0;
      neg_edge_reg <= 0;
    end else begin
      pos_edge_reg <= pos_edge;
      neg_edge_reg <= neg_edge;
    end
  end

endmodule
