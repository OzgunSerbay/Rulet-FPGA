// ============================================================================
// uart_rx.v  -  UART alici (8 veri biti, parite yok, 1 stop biti = 8N1)
// ----------------------------------------------------------------------------
// Bilgisayardaki terminalden (PuTTY, Tera Term...) gelen karakterleri alir.
// Her gelen byte icin 'valid' bir clock boyunca 1 olur ve 'data' gecerlidir.
//
// Calisma mantigi:
//   - Hat bosta iken 1'dedir. Start biti 0'dir.
//   - Dusen kenar gorulunce yarim bit sure beklenir (bitin ortasina gelinir).
//   - Sonra her bir bit suresinde (DIV clock) bir ornek alinir.
// ============================================================================
module uart_rx #(
    parameter CLK_HZ = 25_000_000,   // FPGA clock frekansi (Hz)
    parameter BAUD   = 115_200       // Haberlesme hizi
)(
    input  wire       clk,
    input  wire       rst,
    input  wire       rx,            // FPGA'nin RX pini (bilgisayardan gelen)
    output reg  [7:0] data  = 8'd0,
    output reg        valid = 1'b0
);
    localparam integer DIV  = CLK_HZ / BAUD;   // 1 bit kac clock surer
    localparam integer HALF = DIV / 2;

    // Dis dunyadan gelen sinyal clock ile senkron degil: 2 flip-flop ile senkronla
    reg rx_s1 = 1'b1, rx_s2 = 1'b1;
    always @(posedge clk) begin
        rx_s1 <= rx;
        rx_s2 <= rx_s1;
    end

    localparam [1:0] BOS = 2'd0, START = 2'd1, VERI = 2'd2, STOP = 2'd3;

    reg [1:0]  durum = BOS;
    reg [15:0] sayac = 16'd0;
    reg [2:0]  bit_no = 3'd0;
    reg [7:0]  kaydirici = 8'd0;

    always @(posedge clk) begin
        valid <= 1'b0;
        if (rst) begin
            durum <= BOS;
            sayac <= 16'd0;
        end else begin
            case (durum)
            BOS: begin
                sayac <= 16'd0;
                if (!rx_s2) durum <= START;          // start biti basladi
            end
            START: begin
                if (sayac == HALF - 1) begin         // start bitinin ortasi
                    sayac <= 16'd0;
                    if (!rx_s2) begin                // hala 0 ise gercek start biti
                        durum  <= VERI;
                        bit_no <= 3'd0;
                    end else
                        durum  <= BOS;               // gurultuymus
                end else
                    sayac <= sayac + 16'd1;
            end
            VERI: begin
                if (sayac == DIV - 1) begin          // veri bitinin ortasi
                    sayac     <= 16'd0;
                    kaydirici <= {rx_s2, kaydirici[7:1]};   // LSB once gelir
                    if (bit_no == 3'd7) durum <= STOP;
                    else                bit_no <= bit_no + 3'd1;
                end else
                    sayac <= sayac + 16'd1;
            end
            STOP: begin
                if (sayac == DIV - 1) begin          // stop bitinin ortasi
                    sayac <= 16'd0;
                    durum <= BOS;
                    if (rx_s2) begin                 // stop biti 1 olmali
                        data  <= kaydirici;
                        valid <= 1'b1;
                    end
                end else
                    sayac <= sayac + 16'd1;
            end
            endcase
        end
    end
endmodule
