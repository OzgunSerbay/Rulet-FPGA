// ============================================================================
// rulet_tablo.v  -  Bir rulet sayisinin ozellikleri (kombinasyonel)
// ----------------------------------------------------------------------------
// Avrupa ruleti: 0..36.  0 = yesil.
// Kirmizi sayilar: 1 3 5 7 9 12 14 16 18 19 21 23 25 27 30 32 34 36
// Geri kalan 1..36 arasi sayilar siyahtir.
// 0 geldiginde tek/cift ve 1-18/19-36 bahisleri KAYBEDER.
// ============================================================================
module rulet_tablo (
    input  wire [5:0] sayi,      // 0..36
    output wire       kirmizi,
    output wire       siyah,
    output wire       yesil,
    output wire       tek,
    output wire       cift,
    output wire       dusuk,     // 1-18
    output wire       yuksek     // 19-36
);
    reg kirmizi_mi;
    always @(*) begin
        case (sayi)
            6'd1,  6'd3,  6'd5,  6'd7,  6'd9,  6'd12,
            6'd14, 6'd16, 6'd18, 6'd19, 6'd21, 6'd23,
            6'd25, 6'd27, 6'd30, 6'd32, 6'd34, 6'd36: kirmizi_mi = 1'b1;
            default:                                  kirmizi_mi = 1'b0;
        endcase
    end

    assign yesil   = (sayi == 6'd0);
    assign kirmizi = kirmizi_mi;
    assign siyah   = !yesil && !kirmizi_mi;
    assign tek     = !yesil &&  sayi[0];
    assign cift    = !yesil && !sayi[0];
    assign dusuk   = (sayi >= 6'd1)  && (sayi <= 6'd18);
    assign yuksek  = (sayi >= 6'd19) && (sayi <= 6'd36);
endmodule
