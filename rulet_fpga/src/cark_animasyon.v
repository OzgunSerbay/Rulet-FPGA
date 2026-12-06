// ============================================================================
// cark_animasyon.v  -  Rulet topunun donmesi (LED'lerde yavaslayan isik)
// ----------------------------------------------------------------------------
// 'baslat' gelince LED'lerde tek bir isik dolasir. Her adimda bekleme suresi
// %12.5 uzar: top once hizli doner, sonra yavaslar ve durur (~3 saniye).
//   adim  : her LED kaymasinda 1 clock'luk darbe
//   bitti : animasyon bitince 1 clock'luk darbe
// ============================================================================
module cark_animasyon #(
    parameter CLK_HZ = 25_000_000,
    parameter N_LED  = 4            // en az 2
)(
    input  wire             clk,
    input  wire             rst,
    input  wire             baslat,
    output reg              calisiyor = 1'b0,
    output reg              adim      = 1'b0,
    output reg              bitti     = 1'b0,
    output reg  [N_LED-1:0] desen     = {N_LED{1'b0}}
);
    localparam [27:0] ILK_BEKLEME = CLK_HZ / 25;        // 40 ms
    localparam [27:0] SON_BEKLEME = (CLK_HZ / 5) * 2;   // 400 ms

    reg [27:0] bekleme = 28'd0;
    reg [27:0] sayac   = 28'd0;

    always @(posedge clk) begin
        adim  <= 1'b0;
        bitti <= 1'b0;
        if (rst) begin
            calisiyor <= 1'b0;
            desen     <= {N_LED{1'b0}};
        end else if (!calisiyor) begin
            if (baslat) begin
                calisiyor <= 1'b1;
                bekleme   <= ILK_BEKLEME;
                sayac     <= 28'd0;
                desen     <= {{(N_LED-1){1'b0}}, 1'b1};
            end
        end else begin
            if (sayac >= bekleme) begin
                sayac   <= 28'd0;
                adim    <= 1'b1;
                desen   <= {desen[N_LED-2:0], desen[N_LED-1]};   // isik kayar
                bekleme <= bekleme + (bekleme >> 3);              // yavasla
                if (bekleme > SON_BEKLEME) begin
                    calisiyor <= 1'b0;
                    bitti     <= 1'b1;
                end
            end else
                sayac <= sayac + 28'd1;
        end
    end
endmodule
