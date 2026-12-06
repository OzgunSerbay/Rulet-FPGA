// ============================================================================
// rulet_oyun.v  -  Rulet oyununun beyni (durum makinesi + mesajlar + bakiye)
// ----------------------------------------------------------------------------
// Bahis tuslari (buyuk/kucuk harf fark etmez):
//   K = Kirmizi   S = Siyah   T = Tek   C = Cift
//   A = 1-18      B = 19-36   Y = Yesil (0)
//   Enter / Bosluk / karttaki buton = Carki cevir
//   X = bahisleri temizle   R = oyunu sifirla   ? = yardim
//
// Her bahis 10 puandir. Ayni anda birden fazla bahis secilebilir.
// Odeme: Yesil 35'e 1 (10 yatir, 360 geri al), digerleri 1'e 1 (10 -> 20).
// 0 gelirse yesil disindaki tum bahisler kaybeder.
//
// Durumlar:
//   ACILIS -> (karsilama yaz) -> BEKLE
//   BEKLE  : tus bekler. Bahis tusu -> bahsi ac/kapa, durumu yaz.
//            Cevir -> kontrol et, bakiyeden dus, "Cark donuyor" yaz -> DON
//   DON    : LED animasyonu doner, her adimda "." yazilir
//   SEC    : LFSR'den 0..36 arasi sayi alinir
//   HESAP  : kazanc hesaplanir, bakiye guncellenir, sonuc yazilir -> BEKLE
// ============================================================================
module rulet_oyun #(
    parameter N_MSG = 64                       // uart_yazici ile ayni olmali
)(
    input  wire             clk,
    input  wire             rst,
    // girisler
    input  wire [7:0]       rx_data,
    input  wire             rx_valid,
    input  wire             btn_cevir,         // debounce edilmis darbe
    input  wire [15:0]      rnd,               // LFSR
    // mesaj yazici
    output reg              yaz_baslat = 1'b0,
    output reg  [8*N_MSG-1:0] metin,
    input  wire             yaz_bitti,
    // LED animasyonu
    output reg              anim_baslat = 1'b0,
    input  wire             anim_adim,
    input  wire             anim_bitti,
    // LED modu: 0 bekliyor, 1 donuyor, 2 kazandi, 3 kaybetti
    output reg  [1:0]       led_mod = 2'd0
);
    // ------------------------------------------------------------------ sabitler
    localparam [15:0] CRLF         = {8'h0D, 8'h0A};   // satir sonu
    localparam [15:0] BAS_BAKIYE   = 16'd100;

    localparam [1:0]  LED_BOS = 2'd0, LED_DON = 2'd1, LED_KAZANDI = 2'd2, LED_KAYBETTI = 2'd3;

    // durumlar
    localparam [2:0]  S_ACILIS    = 3'd0,
                      S_BEKLE     = 3'd1,
                      S_YAZ       = 3'd2,
                      S_YAZ_BEKLE = 3'd3,
                      S_DON_BASLA = 3'd4,
                      S_DON       = 3'd5,
                      S_SEC       = 3'd6,
                      S_HESAP     = 3'd7;

    // mesajlar
    localparam [4:0]  M_YOK         = 5'd0,
                      M_BASLIK      = 5'd1,
                      M_Y1          = 5'd2,
                      M_Y2          = 5'd3,
                      M_Y3          = 5'd4,
                      M_Y4          = 5'd5,
                      M_Y5          = 5'd6,
                      M_DURUM       = 5'd7,
                      M_DONUYOR     = 5'd8,
                      M_NOKTA       = 5'd9,
                      M_SONUC1      = 5'd10,
                      M_SONUC2      = 5'd11,
                      M_SONUC3      = 5'd12,
                      M_HATA_BAHIS  = 5'd13,
                      M_HATA_BAKIYE = 5'd14,
                      M_SIFIR       = 5'd15,
                      M_GECERSIZ    = 5'd16;

    // bahis bitleri
    localparam B_KIRMIZI = 0, B_SIYAH = 1, B_TEK = 2, B_CIFT = 3,
               B_DUSUK   = 4, B_YUKSEK = 5, B_YESIL = 6;

    // ------------------------------------------------------------------ registerlar
    reg [2:0]  durum      = S_ACILIS;
    reg [2:0]  donus      = S_BEKLE;          // mesaj bitince donulecek durum
    reg [4:0]  msg        = M_YOK;
    reg [6:0]  bahis      = 7'd0;
    reg [15:0] bakiye     = BAS_BAKIYE;
    reg [5:0]  sayi       = 6'd0;
    reg        anim_tamam = 1'b0;
    reg [3:0]  sec_sayac  = 4'd0;

    // ------------------------------------------------------------------ sayi ozellikleri
    wire kirmizi, siyah, yesil, tek, cift, dusuk, yuksek;
    rulet_tablo tablo (
        .sayi(sayi), .kirmizi(kirmizi), .siyah(siyah), .yesil(yesil),
        .tek(tek), .cift(cift), .dusuk(dusuk), .yuksek(yuksek)
    );

    // hangi bahisler kazandi?
    wire [6:0] kazanan = bahis & {yesil, yuksek, dusuk, cift, tek, siyah, kirmizi};

    // secili bahis sayisi ve toplam tutar (her biri 10 puan)
    wire [2:0]  bahis_sayisi = bahis[0] + bahis[1] + bahis[2] + bahis[3]
                             + bahis[4] + bahis[5] + bahis[6];
    wire [15:0] tutar        = bahis_sayisi * 16'd10;

    // geri odenen: 1'e 1 bahis -> 20, yesil -> 360
    wire [2:0]  kazanan_sayisi = kazanan[0] + kazanan[1] + kazanan[2]
                               + kazanan[3] + kazanan[4] + kazanan[5];
    wire [15:0] kazanc = kazanan_sayisi * 16'd20 + (kazanan[B_YESIL] ? 16'd360 : 16'd0);

    wire [16:0] yeni_bakiye = {1'b0, bakiye} + {1'b0, kazanc};

    // ------------------------------------------------------------------ yardimci fonksiyonlar
    // Sayiyi 5 haneli ASCII'ye cevirir. Bastaki sifirlar 0x00 olur (yazici atlar).
    // "double dabble" algoritmasi: ikilik -> BCD
    function [39:0] ondalik;
        input [15:0] deger;
        reg   [19:0] bcd;
        reg          basladi;
        reg   [3:0]  hane;
        integer      i, j;
        begin
            bcd = 20'd0;
            for (i = 15; i >= 0; i = i - 1) begin
                for (j = 0; j < 5; j = j + 1)
                    if (bcd[4*j +: 4] >= 4'd5)
                        bcd[4*j +: 4] = bcd[4*j +: 4] + 4'd3;
                bcd = {bcd[18:0], deger[i]};
            end
            basladi = 1'b0;
            for (j = 4; j >= 0; j = j - 1) begin
                hane = bcd[4*j +: 4];
                if (hane != 4'd0 || j == 0) basladi = 1'b1;
                ondalik[8*j +: 8] = basladi ? (8'h30 + hane) : 8'h00;
            end
        end
    endfunction

    // bir mesajdan sonra hangi mesaj gelir?
    function [4:0] sonraki;
        input [4:0] m;
        begin
            case (m)
                M_BASLIK: sonraki = M_Y1;
                M_Y1:     sonraki = M_Y2;
                M_Y2:     sonraki = M_Y3;
                M_Y3:     sonraki = M_Y4;
                M_Y4:     sonraki = M_Y5;
                M_Y5:     sonraki = M_DURUM;
                M_SIFIR:  sonraki = M_DURUM;
                M_SONUC1: sonraki = M_SONUC2;
                M_SONUC2: sonraki = M_SONUC3;
                M_SONUC3: sonraki = M_DURUM;
                default:  sonraki = M_YOK;
            endcase
        end
    endfunction

    // ------------------------------------------------------------------ mesaj metinleri
    // Terminalde Turkce karakter sorunu olmasin diye ASCII kullanildi.
    // Her mesaj en fazla N_MSG (64) karakter olmali.
    reg [8*7-1:0]  renk_yazi;
    reg [8*4-1:0]  tekcift_yazi;
    reg [8*5-1:0]  aralik_yazi;
    reg [8*11-1:0] sonuc_yazi;

    always @(*) begin
        renk_yazi    = yesil ? "YESIL" : (kirmizi ? "KIRMIZI" : "SIYAH");
        tekcift_yazi = yesil ? 32'd0   : (tek ? "TEK" : "CIFT");
        aralik_yazi  = yesil ? 40'd0   : (dusuk ? "1-18" : "19-36");
        sonuc_yazi   = (kazanc > tutar)  ? "KAZANDINIZ!" :
                       (kazanc == tutar) ? "BASA BAS"    : "KAYBETTINIZ";

        metin = {8*N_MSG{1'b0}};
        case (msg)
        M_BASLIK:  metin = {CRLF, "====== FPGA RULET MASASI  -  Kuantek TriPi ======", CRLF};
        M_Y1:      metin = {"Bahis tuslari:  K=Kirmizi  S=Siyah  T=Tek  C=Cift", CRLF};
        M_Y2:      metin = {"                A=1-18     B=19-36  Y=Yesil (0)", CRLF};
        M_Y3:      metin = {"Cevir: Enter, Bosluk veya karttaki buton", CRLF};
        M_Y4:      metin = {"X=Bahisleri temizle  R=Oyunu sifirla  ?=Yardim", CRLF};
        M_Y5:      metin = {"Her bahis 10 puan. Yesil 35'e 1, digerleri 1'e 1 oder", CRLF};
        M_DURUM:   metin = {CRLF, "Bahisler: ",
                            bahis[B_KIRMIZI] ? "K " : "- ",
                            bahis[B_SIYAH]   ? "S " : "- ",
                            bahis[B_TEK]     ? "T " : "- ",
                            bahis[B_CIFT]    ? "C " : "- ",
                            bahis[B_DUSUK]   ? "A " : "- ",
                            bahis[B_YUKSEK]  ? "B " : "- ",
                            bahis[B_YESIL]   ? "Y " : "- ",
                            "| Tutar: ", ondalik(tutar),
                            " | Bakiye: ", ondalik(bakiye), CRLF, "> "};
        M_DONUYOR: metin = {CRLF, "Cark donuyor "};
        M_NOKTA:   metin = ".";
        M_SONUC1:  metin = {CRLF, ">>> Sayi: ", ondalik({10'd0, sayi}), "  ",
                            renk_yazi, "  ", tekcift_yazi, "  ", aralik_yazi, CRLF};
        M_SONUC2:  metin = {"    Kazanan bahisler: ",
                            kazanan[B_KIRMIZI] ? "K " : 16'd0,
                            kazanan[B_SIYAH]   ? "S " : 16'd0,
                            kazanan[B_TEK]     ? "T " : 16'd0,
                            kazanan[B_CIFT]    ? "C " : 16'd0,
                            kazanan[B_DUSUK]   ? "A " : 16'd0,
                            kazanan[B_YUKSEK]  ? "B " : 16'd0,
                            kazanan[B_YESIL]   ? "Y " : 16'd0,
                            (kazanan == 7'd0)  ? "yok" : 24'd0, CRLF};
        M_SONUC3:  metin = {"    Yatirilan: ", ondalik(tutar),
                            "  Geri alinan: ", ondalik(kazanc),
                            "  => ", sonuc_yazi, CRLF};
        M_HATA_BAHIS:  metin = {CRLF, "Once bahis secin! (K S T C A B Y)", CRLF, "> "};
        M_HATA_BAKIYE: metin = {CRLF, "Yetersiz bakiye! Bahsi azaltin veya R'ye basin.", CRLF, "> "};
        M_SIFIR:   metin = {CRLF, "Oyun sifirlandi. Bakiye: 100 puan.", CRLF};
        M_GECERSIZ:metin = {CRLF, "Gecersiz tus. Yardim icin ? basin.", CRLF, "> "};
        default:   metin = {8*N_MSG{1'b0}};
        endcase
    end

    // ------------------------------------------------------------------ gelen tus
    // Buyuk harfi kucuge cevir, karttaki buton = Enter
    wire [7:0] gelen = (rx_data >= "A" && rx_data <= "Z") ? (rx_data + 8'd32) : rx_data;
    wire [7:0] tus   = btn_cevir ? 8'h0D : gelen;
    wire       tus_var = btn_cevir || rx_valid;

    // ------------------------------------------------------------------ durum makinesi
    always @(posedge clk) begin
        yaz_baslat  <= 1'b0;
        anim_baslat <= 1'b0;

        if (rst) begin
            durum   <= S_ACILIS;
            bahis   <= 7'd0;
            bakiye  <= BAS_BAKIYE;
            led_mod <= LED_BOS;
        end else begin
            case (durum)
            // ---------------------------------------------------------- acilis
            S_ACILIS: begin
                msg   <= M_BASLIK;
                donus <= S_BEKLE;
                durum <= S_YAZ;
            end

            // ---------------------------------------------------------- tus bekle
            S_BEKLE: begin
                if (tus_var && tus != 8'h0A) begin     // LF (\n) yok sayilir
                    led_mod <= LED_BOS;
                    donus   <= S_BEKLE;
                    durum   <= S_YAZ;
                    msg     <= M_DURUM;
                    case (tus)
                        "k": bahis[B_KIRMIZI] <= ~bahis[B_KIRMIZI];
                        "s": bahis[B_SIYAH]   <= ~bahis[B_SIYAH];
                        "t": bahis[B_TEK]     <= ~bahis[B_TEK];
                        "c": bahis[B_CIFT]    <= ~bahis[B_CIFT];
                        "a": bahis[B_DUSUK]   <= ~bahis[B_DUSUK];
                        "b": bahis[B_YUKSEK]  <= ~bahis[B_YUKSEK];
                        "y": bahis[B_YESIL]   <= ~bahis[B_YESIL];
                        "x": bahis <= 7'd0;
                        "r": begin
                            bahis  <= 7'd0;
                            bakiye <= BAS_BAKIYE;
                            msg    <= M_SIFIR;
                        end
                        "?", "h": msg <= M_Y1;
                        8'h0D, " ": begin                        // CEVIR
                            if (bahis == 7'd0)
                                msg <= M_HATA_BAHIS;
                            else if (bakiye < tutar)
                                msg <= M_HATA_BAKIYE;
                            else begin
                                bakiye  <= bakiye - tutar;
                                msg     <= M_DONUYOR;
                                donus   <= S_DON_BASLA;
                                led_mod <= LED_DON;
                            end
                        end
                        default: msg <= M_GECERSIZ;
                    endcase
                end
            end

            // ---------------------------------------------------------- mesaj yaz
            S_YAZ: begin
                yaz_baslat <= 1'b1;
                durum      <= S_YAZ_BEKLE;
            end
            S_YAZ_BEKLE: begin
                if (yaz_bitti) begin
                    if (sonraki(msg) == M_YOK)
                        durum <= donus;
                    else begin
                        msg   <= sonraki(msg);
                        durum <= S_YAZ;
                    end
                end
            end

            // ---------------------------------------------------------- cark
            S_DON_BASLA: begin
                anim_baslat <= 1'b1;
                anim_tamam  <= 1'b0;
                sec_sayac   <= 4'd0;
                durum       <= S_DON;
            end
            S_DON: begin
                if (anim_tamam)
                    durum <= S_SEC;
                else if (anim_adim) begin                // her adimda bir nokta
                    msg   <= M_NOKTA;
                    donus <= S_DON;
                    durum <= S_YAZ;
                end
            end
            S_SEC: begin
                // LFSR'nin alt 6 biti 0..63 arasidir. 37'den kucukse kabul et,
                // degilse 16 clock sonra tekrar dene. (LFSR her clock'ta sadece
                // 1 bit kayar; hemen sonraki deger bir oncekinin kaydirilmisi
                // oldugu icin sonuc 18..31'e yigilirdi. 16 clock sonra 16 bitin
                // hepsi yenilenmis olur ve 0..36 esit olasilikli kalir.)
                sec_sayac <= sec_sayac + 4'd1;
                if (sec_sayac == 4'd0 && rnd[5:0] < 6'd37) begin
                    sayi  <= rnd[5:0];
                    durum <= S_HESAP;
                end
            end
            S_HESAP: begin
                bakiye  <= yeni_bakiye[16] ? 16'hFFFF : yeni_bakiye[15:0];
                led_mod <= (kazanc > tutar) ? LED_KAZANDI : LED_KAYBETTI;
                msg     <= M_SONUC1;
                donus   <= S_BEKLE;
                durum   <= S_YAZ;
            end
            default: durum <= S_ACILIS;
            endcase

            // animasyon bitti darbesini kacirmamak icin sakla
            if (anim_bitti) anim_tamam <= 1'b1;
        end
    end
endmodule
