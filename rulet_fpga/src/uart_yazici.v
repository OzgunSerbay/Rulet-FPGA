// ============================================================================
// uart_yazici.v  -  Bir metni (string) UART'tan karakter karakter gonderir
// ----------------------------------------------------------------------------
// 'metin' N byte genisligindedir. Verilog'da "ABC" gibi bir string sag
// tarafa yaslanir, solda kalan byte'lar 0 olur. Bu modul en soldaki byte'tan
// baslayarak gonderir ve 0 olan byte'lari ATLAR. Boylece farkli uzunluktaki
// mesajlar ve bos birakilan alanlar sorunsuz yazilir.
//
// 'baslat' -> gonderim baslar,  bitince 'bitti' 1 clock boyunca 1 olur.
// 'metin' gonderim boyunca degismemelidir.
// ============================================================================
module uart_yazici #(
    parameter N = 64                     // mesajin en fazla kac karakter olabilecegi
)(
    input  wire           clk,
    input  wire           rst,
    input  wire           baslat,
    input  wire [8*N-1:0] metin,
    output reg            bitti = 1'b0,
    // uart_tx baglantisi
    output wire [7:0]     tx_data,
    output wire           tx_valid,
    input  wire           tx_ready
);
    reg       calisiyor = 1'b0;
    reg [7:0] idx = 8'd0;                // N-1 .. 0 (soldan saga)

    wire [7:0] karakter = metin[8*idx +: 8];

    assign tx_data  = karakter;
    assign tx_valid = calisiyor && (karakter != 8'h00);

    always @(posedge clk) begin
        bitti <= 1'b0;
        if (rst) begin
            calisiyor <= 1'b0;
        end else if (!calisiyor) begin
            if (baslat) begin
                calisiyor <= 1'b1;
                idx       <= N - 1;
            end
        end else if (karakter == 8'h00 || tx_ready) begin
            // ya bos byte'i atliyoruz ya da uart_tx karakteri bu clock'ta aldi
            if (idx == 8'd0) begin
                calisiyor <= 1'b0;
                bitti     <= 1'b1;
            end else
                idx <= idx - 8'd1;
        end
    end
endmodule
