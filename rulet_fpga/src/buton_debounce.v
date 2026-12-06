// ============================================================================
// buton_debounce.v  -  Buton zipalamasini (bounce) temizler
// ----------------------------------------------------------------------------
// Mekanik buton basilinca birkac ms boyunca 0-1 arasinda titrer. Sinyal
// MS milisaniye boyunca sabit kalirsa yeni durum kabul edilir.
// Butona her basista 'basildi' bir clock boyunca 1 olur.
// ============================================================================
module buton_debounce #(
    parameter CLK_HZ     = 25_000_000,
    parameter MS         = 20,     // kararlilik suresi (ms)
    parameter ACTIVE_LOW = 1       // 1: basinca 0 veren buton (pull-up'li)
)(
    input  wire clk,
    input  wire btn_in,
    output reg  basildi = 1'b0
);
    localparam integer LIMIT = (CLK_HZ / 1000) * MS;

    // senkronizasyon (bosta iken buton "basilmamis" seviyesinde baslar)
    reg s1 = ACTIVE_LOW ? 1'b1 : 1'b0;
    reg s2 = ACTIVE_LOW ? 1'b1 : 1'b0;
    always @(posedge clk) begin
        s1 <= btn_in;
        s2 <= s1;
    end

    wire seviye = ACTIVE_LOW ? ~s2 : s2;   // 1 = basili

    reg        kararli = 1'b0;
    reg [23:0] sayac   = 24'd0;

    always @(posedge clk) begin
        basildi <= 1'b0;
        if (seviye == kararli)
            sayac <= 24'd0;
        else if (sayac == LIMIT - 1) begin
            sayac   <= 24'd0;
            kararli <= seviye;
            if (seviye) basildi <= 1'b1;   // yeni basildi
        end else
            sayac <= sayac + 24'd1;
    end
endmodule
