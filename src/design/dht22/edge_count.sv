module edge_count #(
    parameter integer CLK_SPEED = 100_000_000
) (
    input logic clk,
    input logic arstn,
    input logic rst_cnt,
    input logic en_cnt,
    output unsigned [31:0] current_count,
    output unsigned [31:0] previous_count
);
  logic unsigned [31:0] cnt, local_previous_cnt;

  assign current_count  = cnt;
  assign previous_count = local_previous_cnt;

  always_ff @(posedge clk or negedge arstn) begin
    if (!arstn) begin
      cnt <= 0;
      local_previous_cnt <= 0;
    end else begin
      if (en_cnt == 1) begin
        if (rst_cnt == 1) begin
          local_previous_cnt <= cnt;
          cnt <= 0;
        end else begin
          cnt <= cnt + 1;
        end
      end
    end
  end

endmodule
