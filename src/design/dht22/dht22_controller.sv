

typedef enum logic [2:0] {
  IDLE,
  INIT,
  WAIT_INIT,
  RESPONSE,
  RESPONSE_WAIT,
  READ_DATA
} dht22_controller_state_t;

module dht22_controller (
    input logic clk,
    input logic arstn,
    input logic en,
    input logic pos_edge,
    input logic neg_edge,
    input logic recv_full,
    input unsigned [31:0] cur_cnt,
    input unsigned [31:0] prev_cnt,
    output logic edge_cnt_en,
    output logic bit_detector_en,
    output logic valid_data,
    output logic rst,
    output logic signal_oe
);

  dht22_controller_state_t cur_state, next_state;

  logic reg_valid_data, next_valid_data;

  assign valid_data = reg_valid_data;

  always_ff @(posedge clk or negedge arstn) begin
    if (!arstn) begin
      cur_state <= IDLE;
    end else begin
      cur_state <= next_state;
      reg_valid_data <= next_valid_data;
    end
  end

  always_comb begin
    next_state = cur_state;
    rst = 0;
    signal_oe = 0;

    edge_cnt_en = 0;
    bit_detector_en = 0;

    next_valid_data = 0;

    case (cur_state)
      IDLE: begin
        next_valid_data = reg_valid_data;
        if (en) begin
          next_state = INIT;
          rst = 1;
        end
      end
      // Pull down the signal for 10 ms to signal the senso to start operation
      INIT: begin
        signal_oe   = 1;
        edge_cnt_en = 1;
        if (cur_cnt > 1_000_000) begin
          next_state = WAIT_INIT;
          rst = 1;
        end
      end

      // Wait for the sensor to process the init signal, 20-40 us
      WAIT_INIT: begin
        edge_cnt_en = 1;

        if (cur_cnt > 10_000) begin
          rst = 1;
          next_state = IDLE;
        end

        if (neg_edge) begin
          next_state = RESPONSE;
        end
      end

      // Check if the sensor answers with a low signal of 80 us
      RESPONSE: begin
        edge_cnt_en = 1;

        if (cur_cnt > 10_000) begin
          rst = 1;
          next_state = IDLE;
        end

        if (pos_edge) begin
          if (prev_cnt >= 7800 && prev_cnt <= 8200) begin
            next_state = RESPONSE_WAIT;
          end else begin
            next_state = IDLE;
          end
        end
      end

      // Wait until the sending starts
      RESPONSE_WAIT: begin
        edge_cnt_en = 1;

        if (cur_cnt > 10_000) begin
          rst = 1;
          next_state = IDLE;
        end

        if (neg_edge) begin
          if (prev_cnt >= 7800 && prev_cnt <= 8200) begin
            next_state = READ_DATA;
          end else begin
            next_state = IDLE;
          end
        end
      end

      READ_DATA: begin
        edge_cnt_en = 1;
        bit_detector_en = 1;

        if (recv_full) begin
          next_state = IDLE;
          next_valid_data = 1;
          rst = 1;
        end
      end
      default: next_state = IDLE;
    endcase
  end

endmodule
