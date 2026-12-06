// ============================================================================
// uart_tx.v  -  UART verici (8N1)
// ----------------------------------------------------------------------------
// 'ready' 1 iken 'valid' 1 yapilirsa o clock'ta 'data' alinir ve gonderilir.
// Gonderim sirasinda 'ready' 0 olur.
// Cerceve: start(0) + 8 veri biti (LSB once) + stop(1)
// ============================================================================
module uart_tx #(
    parameter CLK_HZ = 25_000_000,
    parameter BAUD   = 115_200
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] data,
    input  wire       valid,
    output wire       ready,
    output reg        tx = 1'b1        // FPGA'nin TX pini (bilgisayara giden)
);
    localparam integer DIV = CLK_HZ / BAUD;

    reg        mesgul = 1'b0;
    reg [9:0]  cerceve = 10'h3FF;      // {stop, veri[7:0], start}
    reg [3:0]  bit_no = 4'd0;          // 0 = start, 1..8 = veri, 9 = stop
    reg [15:0] sayac = 16'd0;

    assign ready = !mesgul;

    always @(posedge clk) begin
        if (rst) begin
            mesgul <= 1'b0;
            tx     <= 1'b1;
        end else if (!mesgul) begin
            tx <= 1'b1;
            if (valid) begin
                cerceve <= {1'b1, data, 1'b0};
                mesgul  <= 1'b1;
                bit_no  <= 4'd0;
                sayac   <= 16'd0;
                tx      <= 1'b0;               // start biti
            end
        end else begin
            if (sayac == DIV - 1) begin
                sayac <= 16'd0;
                if (bit_no == 4'd9)
                    mesgul <= 1'b0;            // stop biti de bitti
                else begin
                    bit_no <= bit_no + 4'd1;
                    tx     <= cerceve[bit_no + 4'd1];
                end
            end else
                sayac <= sayac + 16'd1;
        end
    end
endmodule
