`timescale 1ns / 1ps
// =============================================================================
// Testbench : tb_dht22
// DUT       : dht22 (top-level)
//
// Clock     : 100 MHz  (10 ns period)
// All cycle counts refer to that clock.
//
// DHT22 protocol timing (mapped to 100 MHz clock counts):
//   MCU start-signal  : pull bus LOW  > 500 000 cyc  (~5 ms)
//   MCU release       : release bus HIGH for 2000-4000 cyc (20-40 µs)
//   Sensor resp LOW   : pull bus LOW  for ~8000 cyc (~80 µs)
//   Sensor resp HIGH  : pull bus HIGH for ~8000 cyc (~80 µs)
//   Bit LOW preamble  : 5000 cyc (~50 µs)
//   Bit "0" HIGH      : 2600 cyc (~26 µs)
//   Bit "1" HIGH      : 8000 cyc (~80 µs)  [ONE_CNT default in bit_detector]
// =============================================================================

module tb_dht22;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    localparam int ClkPeriodNs  = 10;      // 100 MHz

    // Cycle counts that satisfy the dht22_controller acceptance windows
    localparam int InitLowCycs      = 1_010_000; // > 500 000 – documented for reference;
                                              // the DUT drives this phase autonomously
    localparam int WaitHighCycs     = 3_000;   // 2000–4000  → triggers WAIT_INIT→RESPONSE
    localparam int RespLowCycs      = 8_000;   // 7900–8100  → triggers RESPONSE→RESPONSE_WAIT
    localparam int RespHighCycs     = 8_000;   // 7900–8100  → triggers RESPONSE_WAIT→READ_DATA
    localparam int BitLowCycs       = 5_000;   // ~50 µs  LOW preamble before every bit
    localparam int BitZeroHighCycs  = 2_600;   // ~26 µs  HIGH → bit "0"
    localparam int BitOneHighCycs   = 8_000;   // ~80 µs  HIGH → bit "1"

    // -------------------------------------------------------------------------
    // Test stimulus payload
    //   40 bits = 16-bit humidity | 16-bit temperature | 8-bit checksum
    //
    //   Humidity    = 16'h0257  →  decimal 599 → 59.9 %RH
    //   Temperature = 16'h0162  →  decimal 354 → 35.4 °C
    //   Checksum    = (0x02 + 0x57 + 0x01 + 0x62) & 0xFF = 0xBC
    // -------------------------------------------------------------------------
    localparam logic [15:0] HumVal  = 16'h0257;
    localparam logic [15:0] TempVal = 16'h0162;
    localparam logic [ 7:0] CsumVal = 8'hBC;
    localparam logic [39:0] Payload = {HumVal, TempVal, CsumVal};

    // -------------------------------------------------------------------------
    // DUT signals
    // -------------------------------------------------------------------------
    logic clk;
    logic arstn;
    wire  dht22_signal;          // bidirectional data bus

    // Pull-up resistor on the bus: idle state is HIGH
    assign (weak1, highz0) dht22_signal = 1'b1;

    // Sensor-side driver: when sensor_drive_low=1 the sensor pulls the bus LOW
    logic sensor_drive_low;
    assign dht22_signal = sensor_drive_low ? 1'b0 : 1'bz;

    // -------------------------------------------------------------------------
    // DUT instantiation
    // AXI4-Lite ports are stubbed out: inputs tied off, outputs left open.
    // The controller enable is driven directly via force/release in the test.
    // -------------------------------------------------------------------------
    dht22 u_dut (
        .clk   (clk),
        .arstn (arstn),
        .dht22_signal(dht22_signal),

        // AXI clock / reset – use the same clock; keep reset de-asserted
        .S_AXI_ACLK   (clk),
        .S_AXI_ARESETN(arstn),

        // Write address channel – no write transactions
        .S_AXI_AWADDR (4'b0),
        .S_AXI_AWPROT (3'b0),
        .S_AXI_AWVALID(1'b0),
        .S_AXI_AWREADY(/* open */),

        // Write data channel
        .S_AXI_WDATA (32'b0),
        .S_AXI_WSTRB (4'b0),
        .S_AXI_WVALID(1'b0),
        .S_AXI_WREADY(/* open */),

        // Write response channel
        .S_AXI_BRESP (/* open */),
        .S_AXI_BVALID(/* open */),
        .S_AXI_BREADY(1'b1),

        // Read address channel – no read transactions
        .S_AXI_ARADDR (4'b0),
        .S_AXI_ARPROT (3'b0),
        .S_AXI_ARVALID(1'b0),
        .S_AXI_ARREADY(/* open */),

        // Read data channel
        .S_AXI_RDATA (/* open */),
        .S_AXI_RRESP (/* open */),
        .S_AXI_RVALID(/* open */),
        .S_AXI_RREADY(1'b1)
    );

    // -------------------------------------------------------------------------
    // Clock generation
    // -------------------------------------------------------------------------
    initial clk = 0;
    always #(ClkPeriodNs / 2) clk = ~clk;

    // -------------------------------------------------------------------------
    // Helper tasks
    // -------------------------------------------------------------------------

    // Wait for N clock rising edges
    task automatic wait_cycles(input int n);
        repeat(n) @(posedge clk);
    endtask

    // Sensor pulls bus LOW for `cycs` clock cycles, then releases
    task automatic sensor_low(input int cycs);
        sensor_drive_low = 1;
        wait_cycles(cycs);
        sensor_drive_low = 0;
    endtask

    // Sensor releases bus (HIGH-Z) for `cycs` clock cycles
    task automatic sensor_high(input int cycs);
        sensor_drive_low = 0;
        wait_cycles(cycs);
    endtask

    // Send one DHT22 bit:
    //   LOW preamble for BitLowCycs, then HIGH for duration determined by value
    task automatic send_bit(input logic bit_val);
        int high_cycs;
        high_cycs = bit_val ? BitOneHighCycs : BitZeroHighCycs;
        sensor_low(BitLowCycs);
        sensor_high(high_cycs);
    endtask

    // Send all 40 bits of `data` MSB-first
    task automatic send_payload(input logic [39:0] data);
        for (int i = 39; i >= 0; i--) begin
            send_bit(data[i]);
        end
    endtask

    // -------------------------------------------------------------------------
    // Internal signal probes (hierarchical references for visibility)
    // -------------------------------------------------------------------------
    wire [15:0] received_humidity    = u_dut.detector_humidity;
    wire [31:16] received_temperature = u_dut.detector_temperature;
    wire [39:32] received_checksum    = u_dut.detector_checksum;
    wire         valid_data           = u_dut.valid_data;
    wire         signal_oe            = u_dut.signal_oe;

    // -------------------------------------------------------------------------
    // Main test sequence
    // -------------------------------------------------------------------------
    initial begin
        // ------------------------------------------------------------------
        // 1. Initialise
        // ------------------------------------------------------------------
        sensor_drive_low = 0;
        arstn            = 0;
        wait_cycles(10);
        arstn = 1;
        wait_cycles(5);

        $display("[%0t] Reset released. Starting DHT22 transaction test.", $time);

        // ------------------------------------------------------------------
        // 2. Assert en so the controller moves from IDLE → INIT
        //    The controller drives signal_oe=1 (MCU pulls bus LOW) internally.
        //    We connect en through the wrapper; the top-level dht22 module
        //    ties en=1 via a continuous assignment not exposed on the port,
        //    so we simply force it here.
        // ------------------------------------------------------------------
        force u_dut.en_controller = 1'b1;
        wait_cycles(2);
        force u_dut.en_controller = 1'b0;   // pulse only needed to latch state

        // ------------------------------------------------------------------
        // 3. Wait for the MCU start-signal to complete (INIT state).
        //    The controller drives signal LOW for > 1 000 000 cycles, then
        //    releases (WAIT_INIT state, signal goes HIGH-Z → pulled HIGH).
        // ------------------------------------------------------------------
        $display("[%0t] Waiting for MCU start-signal LOW phase (~10 ms) ...", $time);
        @(posedge clk iff (u_dut.signal_oe === 1'b0));   // MCU released the bus
        $display("[%0t] MCU released bus – entering WAIT_INIT.", $time);

        // ------------------------------------------------------------------
        // 4. MCU holds HIGH for 20–40 µs (2000–4000 cyc); simulate by simply
        //    letting the controller count. The sensor must NOT drive the bus
        //    during this window.
        //    After the MCU hold time the sensor pulls LOW (RESPONSE state).
        // ------------------------------------------------------------------
        wait_cycles(WaitHighCycs);

        // ------------------------------------------------------------------
        // 5. Sensor response: LOW 80 µs → HIGH 80 µs
        // ------------------------------------------------------------------
        $display("[%0t] Sensor: response LOW (~80 µs) ...", $time);
        sensor_low(RespLowCycs);

        $display("[%0t] Sensor: response HIGH (~80 µs) ...", $time);
        sensor_high(RespHighCycs);

        // ------------------------------------------------------------------
        // 6. Send 40 data bits (MSB first)
        // ------------------------------------------------------------------
        $display("[%0t] Sensor: transmitting 40 data bits ...", $time);
        $display("         Payload = 0x%010X", Payload);
        $display("         Humidity    = %0d (raw 0x%04X) -> %0d.%0d %%RH",
                 HumVal, HumVal, HumVal/10, HumVal%10);
        $display("         Temperature = %0d (raw 0x%04X) -> %0d.%0d C",
                 TempVal, TempVal, TempVal/10, TempVal%10);
        $display("         Checksum    = 0x%02X", CsumVal);

        send_payload(Payload);

        // Extra LOW after last bit (as the sensor holds the bus LOW briefly)
        sensor_low(BitLowCycs);
        sensor_drive_low = 0;

        // ------------------------------------------------------------------
        // 7. Wait for the bit_detector to assert full / dht22 to assert
        //    valid_data and return to IDLE
        // ------------------------------------------------------------------
        $display("[%0t] Waiting for valid_data ...", $time);
        @(posedge clk iff (valid_data === 1'b1));

        $display("[%0t] valid_data asserted!", $time);
        $display("         Received humidity    = 0x%04X", received_humidity);
        $display("         Received temperature = 0x%04X", received_temperature);
        $display("         Received checksum    = 0x%02X", received_checksum);

        // ------------------------------------------------------------------
        // 8. Check results
        // ------------------------------------------------------------------
        begin
            logic [15:0] rx_hum, rx_temp;
            logic [ 7:0] rx_csum, calc_csum;

            rx_hum    = received_humidity;
            rx_temp   = received_temperature;
            rx_csum   = received_checksum;
            calc_csum = rx_hum[15:8] + rx_hum[7:0] + rx_temp[15:8] + rx_temp[7:0];

            $display("--- Results ---");
            $display("  Humidity     : %0d.%0d %%RH  (expected %0d.%0d)",
                     rx_hum/10,  rx_hum%10,
                     HumVal/10, HumVal%10);
            $display("  Humidity bin : got %16b  expected %16b", rx_hum,  HumVal);
            $display("  Temperature  : %0d.%0d C    (expected %0d.%0d)",
                     rx_temp/10,  rx_temp%10,
                     TempVal/10, TempVal%10);
            $display("  Temp    bin  : got %16b  expected %16b", rx_temp, TempVal);
            $display("  Checksum RX  : 0x%02X  Calculated: 0x%02X  Expected: 0x%02X",
                     rx_csum, calc_csum, CsumVal);
            $display("  Checksum bin : got %8b  calc %8b  expected %8b",
                     rx_csum, calc_csum, CsumVal);

            if (rx_hum !== HumVal)
                $error("FAIL: Humidity mismatch! Got 0x%04X, expected 0x%04X",
                       rx_hum, HumVal);
            else
                $display("  PASS: Humidity correct.");

            if (rx_temp !== TempVal)
                $error("FAIL: Temperature mismatch! Got 0x%04X, expected 0x%04X",
                       rx_temp, TempVal);
            else
                $display("  PASS: Temperature correct.");

            if (rx_csum !== calc_csum)
                $error("FAIL: Checksum mismatch!");
            else
                $display("  PASS: Checksum correct.");
        end

        // ------------------------------------------------------------------
        // 9. Done
        // ------------------------------------------------------------------
        wait_cycles(20);
        $display("[%0t] Test complete.", $time);
        $finish;
    end

    // -------------------------------------------------------------------------
    // Timeout watchdog: abort if simulation runs too long
    // -------------------------------------------------------------------------
    initial begin
        #(ClkPeriodNs * 5_200_000);  // ~52 ms sim time
        $error("TIMEOUT: Simulation exceeded watchdog limit.");
        $finish;
    end

    // -------------------------------------------------------------------------
    // Waveform dump (optional – comment out if not needed)
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("tb_dht22.vcd");
        $dumpvars(0, tb_dht22);
    end

endmodule
