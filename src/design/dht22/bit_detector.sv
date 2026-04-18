// This module is used during the read phase. It checks the width of the previous pulse and based on it determines the send bit.


module bit_detector #(
    parameter unsigned CENTER_CNT = 5_300
) (
    input logic clk,
    input logic arstn,
    input logic reg_rst,
    input logic detect,
    input unsigned [31:0] previous_cnt,
    input logic enabled,
    output unsigned [15:0] humidity,
    output unsigned [31:16] temperature,
    output unsigned [39:32] checksum,
    output logic full
);


  // Registered inputs
  logic detect_r;
  logic enabled_r;

  always_ff @(posedge clk or negedge arstn) begin
    if (!arstn) begin
      detect_r  <= 0;
      enabled_r <= 0;
    end else begin
      detect_r  <= detect;
      enabled_r <= enabled;
    end
  end

  // Shift register which stores the currently received data
  logic [39:0] current_data, output_data;

  assign humidity = output_data[39:24];
  assign temperature = output_data[23:8];
  assign checksum = output_data[7:0];

  logic next_bit;

  always_ff @(posedge clk or negedge arstn) begin
    if (!arstn) begin
      // Initialize with a 1. This is used to identify if the buffer has been filled.
      current_data <= 1;
      full <= 0;
      output_data <= 0;
    end else begin

      if (reg_rst) begin
        current_data <= 1;
        full <= 0;
      end else if (enabled_r && !full) begin
        if (detect_r) begin
          current_data <= {current_data[$bits(current_data)-2:0], next_bit};
          if (current_data[$bits(current_data)-1] == 1) begin
            full <= 1;
            current_data <= 0;
            output_data <= {current_data[$bits(current_data)-2:0], next_bit};
          end
        end
      end
    end
  end

  // Calculation of the next valid bit.
  always_comb begin
    if (previous_cnt < CENTER_CNT) begin
      next_bit = 0;
    end else begin
      next_bit = 1;
    end
  end


endmodule
