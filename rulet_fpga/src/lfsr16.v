// ============================================================================
// lfsr16.v  -  16 bitlik rastgele sayi ureteci (Galois LFSR)
// ----------------------------------------------------------------------------
// Her clock'ta yeni bir sozde-rastgele deger uretir. Polinom
// x^16 + x^14 + x^13 + x^11 + 1 maksimum periyotludur: 0 haric tum 65535
// degeri sirayla gezer.
//
// Neden yeterince rastgele? LFSR saniyede milyonlarca kez degisir. Oyuncunun
// tusa/butona bastigi an ise insan zamanlamasidir ve tahmin edilemez. Sayi
// cark durdugu anda okundugu icin sonuc her seferinde farklidir.
// ============================================================================
module lfsr16 (
    input  wire        clk,
    output reg  [15:0] q = 16'hACE1     // 0 olmayan herhangi bir baslangic
);
    always @(posedge clk)
        q <= {1'b0, q[15:1]} ^ (q[0] ? 16'hB400 : 16'h0000);
endmodule
