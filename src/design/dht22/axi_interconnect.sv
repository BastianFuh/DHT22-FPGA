// AXI4-Lite slave interconnect for the DHT22 sensor.
//
// Register map (word-addressed, byte offset):
//   0x00 (reg 0) - humidity    [31:0]  (read-only,  upper 16 bits are zero)
//   0x04 (reg 1) - temperature [31:0]  (read-only,  upper 16 bits are zero)
//   0x08 (reg 2) - checksum    [31:0]  (read-only,  upper 24 bits are zero)
//   0x0C (reg 3) - control     [31:0]  (read/write, bit[0] = enable output)
//
// The humidity/temperature/checksum registers are updated from the external
// data inputs on the rising clock edge when data_valid is asserted.
// The control register is writable by the AXI master; bit[0] drives the
// enable output port.

module axi_interconnect #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 4
) (
    // -------------------------------------------------------------------
    // DHT22 data inputs
    // -------------------------------------------------------------------
    input logic [31:0] humidity,
    input logic [31:0] temperature,
    input logic [31:0] checksum,
    input logic        data_valid,

    // -------------------------------------------------------------------
    // AXI4-Lite slave interface
    // -------------------------------------------------------------------
    input logic S_AXI_ACLK,
    input logic S_AXI_ARESETN,

    // Write address channel
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,
    input  logic [                   2:0] S_AXI_AWPROT,
    input  logic                          S_AXI_AWVALID,
    output logic                          S_AXI_AWREADY,

    // Write data channel
    input  logic [    C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,
    input  logic [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input  logic                              S_AXI_WVALID,
    output logic                              S_AXI_WREADY,

    // Write response channel
    output logic [1:0] S_AXI_BRESP,
    output logic       S_AXI_BVALID,
    input  logic       S_AXI_BREADY,

    // Read address channel
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,
    input  logic [                   2:0] S_AXI_ARPROT,
    input  logic                          S_AXI_ARVALID,
    output logic                          S_AXI_ARREADY,

    // Read data channel
    output logic [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,
    output logic [                   1:0] S_AXI_RRESP,
    output logic                          S_AXI_RVALID,
    input  logic                          S_AXI_RREADY,

    // -------------------------------------------------------------------
    // Control outputs
    // -------------------------------------------------------------------
    output logic enable
);

  // ------------------------------------------------------------------
  // Local address decode constants
  // ADDR_LSB = 2 for 32-bit data width (drop byte-select bits)
  // OPT_MEM_ADDR_BITS covers 3 registers -> 2 bits needed
  // ------------------------------------------------------------------
  localparam integer ADDR_LSB = (C_S_AXI_DATA_WIDTH / 32) + 1;  // 2
  localparam integer OPT_MEM_ADDR_BITS = 1;  // 2-bit register index

  // ------------------------------------------------------------------
  // Internal registers
  // ------------------------------------------------------------------
  logic [C_S_AXI_DATA_WIDTH-1:0] reg_humidity;
  logic [C_S_AXI_DATA_WIDTH-1:0] reg_temperature;
  logic [C_S_AXI_DATA_WIDTH-1:0] reg_checksum;
  logic [C_S_AXI_DATA_WIDTH-1:0] reg_control;  // bit[0] = enable

  assign enable = reg_control[0];

  // Latch sensor data whenever data_valid is pulsed
  always_ff @(posedge S_AXI_ACLK or negedge S_AXI_ARESETN) begin
    if (!S_AXI_ARESETN) begin
      reg_humidity    <= '0;
      reg_temperature <= '0;
      reg_checksum    <= '0;
    end else if (data_valid) begin
      reg_humidity    <= humidity;
      reg_temperature <= temperature;
      reg_checksum    <= checksum;
    end
  end

  // ------------------------------------------------------------------
  // Control register write logic
  // Written by the AXI master; write strobe selects active byte lanes.
  // eff_awaddr: use the live address when address and data arrive in the
  // same cycle, otherwise use the registered address captured by the FSM.
  // ------------------------------------------------------------------

  // ------------------------------------------------------------------
  // Write channel state machine
  // ------------------------------------------------------------------
  typedef enum logic [1:0] {
    W_IDLE,
    W_ADDR,
    W_DATA
  } write_state_t;

  write_state_t w_state;

  logic [C_S_AXI_ADDR_WIDTH-1:0] axi_awaddr_r;
  logic [C_S_AXI_ADDR_WIDTH-1:0] eff_awaddr;
  assign eff_awaddr = S_AXI_AWVALID ? S_AXI_AWADDR : axi_awaddr_r;

  always_ff @(posedge S_AXI_ACLK or negedge S_AXI_ARESETN) begin
    if (!S_AXI_ARESETN) begin
      w_state       <= W_IDLE;
      axi_awaddr_r  <= '0;
      S_AXI_AWREADY <= 1'b0;
      S_AXI_WREADY  <= 1'b0;
      S_AXI_BVALID  <= 1'b0;
      S_AXI_BRESP   <= 2'b00;
    end else begin
      case (w_state)
        W_IDLE: begin
          S_AXI_AWREADY <= 1'b1;
          S_AXI_WREADY  <= 1'b1;
          w_state       <= W_ADDR;
        end

        W_ADDR: begin
          if (S_AXI_AWVALID && S_AXI_AWREADY) begin
            axi_awaddr_r <= S_AXI_AWADDR;
            if (S_AXI_WVALID) begin
              // Address and data arrived together
              S_AXI_AWREADY <= 1'b1;
              S_AXI_BVALID  <= 1'b1;
              w_state       <= W_ADDR;
            end else begin
              // Wait for data separately
              S_AXI_AWREADY <= 1'b0;
              w_state       <= W_DATA;
              if (S_AXI_BREADY && S_AXI_BVALID) S_AXI_BVALID <= 1'b0;
            end
          end else begin
            if (S_AXI_BREADY && S_AXI_BVALID) S_AXI_BVALID <= 1'b0;
          end
        end

        W_DATA: begin
          if (S_AXI_WVALID) begin
            w_state       <= W_ADDR;
            S_AXI_BVALID  <= 1'b1;
            S_AXI_AWREADY <= 1'b1;
          end else begin
            if (S_AXI_BREADY && S_AXI_BVALID) S_AXI_BVALID <= 1'b0;
          end
        end

        default: w_state <= W_IDLE;
      endcase
    end
  end

  // Write data into the control register when a write transaction completes.
  // The register is self-clearing: it resets to zero on the cycle after it
  // is written, so bit[0] (enable) produces a single-cycle pulse.
  always_ff @(posedge S_AXI_ACLK or negedge S_AXI_ARESETN) begin
    if (!S_AXI_ARESETN) begin
      reg_control <= '0;
    end else begin
      reg_control <= '0;  // self-clear by default
      if (S_AXI_WVALID && S_AXI_WREADY) begin
        if (eff_awaddr[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB] == 2'h3) begin
          for (int b = 0; b < C_S_AXI_DATA_WIDTH / 8; b++) begin
            if (S_AXI_WSTRB[b]) reg_control[b*8+:8] <= S_AXI_WDATA[b*8+:8];
          end
        end
      end
    end
  end

  // ------------------------------------------------------------------
  // Read channel state machine
  // ------------------------------------------------------------------
  typedef enum logic [1:0] {
    R_IDLE,
    R_ADDR,
    R_DATA
  } read_state_t;

  read_state_t r_state;

  logic [C_S_AXI_ADDR_WIDTH-1:0] axi_araddr_r;

  always_ff @(posedge S_AXI_ACLK or negedge S_AXI_ARESETN) begin
    if (!S_AXI_ARESETN) begin
      r_state       <= R_IDLE;
      axi_araddr_r  <= '0;
      S_AXI_ARREADY <= 1'b0;
      S_AXI_RVALID  <= 1'b0;
      S_AXI_RRESP   <= 2'b00;
    end else begin
      case (r_state)
        R_IDLE: begin
          S_AXI_ARREADY <= 1'b1;
          r_state       <= R_ADDR;
        end

        R_ADDR: begin
          if (S_AXI_ARVALID && S_AXI_ARREADY) begin
            axi_araddr_r  <= S_AXI_ARADDR;
            S_AXI_ARREADY <= 1'b0;
            S_AXI_RVALID  <= 1'b1;
            r_state       <= R_DATA;
          end
        end

        R_DATA: begin
          if (S_AXI_RVALID && S_AXI_RREADY) begin
            S_AXI_RVALID  <= 1'b0;
            S_AXI_ARREADY <= 1'b1;
            r_state       <= R_ADDR;
          end
        end

        default: r_state <= R_IDLE;
      endcase
    end
  end

  // ------------------------------------------------------------------
  // Read data mux
  // Bits [ADDR_LSB+OPT_MEM_ADDR_BITS : ADDR_LSB] select the register:
  //   2'h0 -> humidity    (offset 0x00)
  //   2'h1 -> temperature (offset 0x04)
  //   2'h2 -> checksum    (offset 0x08)
  //   2'h3 -> control     (offset 0x0C)
  // ------------------------------------------------------------------
  always_comb begin
    case (axi_araddr_r[ADDR_LSB+OPT_MEM_ADDR_BITS:ADDR_LSB])
      2'h0:    S_AXI_RDATA = reg_humidity;
      2'h1:    S_AXI_RDATA = reg_temperature;
      2'h2:    S_AXI_RDATA = reg_checksum;
      2'h3:    S_AXI_RDATA = reg_control;
      default: S_AXI_RDATA = '0;
    endcase
  end

endmodule
