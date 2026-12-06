// ============================================================================
// tb_rulet.v  -  Rulet masasi testbench (Icarus Verilog ile calisir)
// ----------------------------------------------------------------------------
// - Bilgisayar gibi davranir: UART'tan tus gonderir, FPGA'nin yazdiklarini
//   ekrana basar.
// - Her cevirmede kazanci kendi modeliyle hesaplayip FPGA'nin bakiyesiyle
//   karsilastirir. Hata olursa "HATA" yazar.
// Calistirma:  iverilog -o sim.out tb_rulet.v ../src/*.v  &&  vvp sim.out
// ============================================================================
`timescale 1ns/1ps
module tb_rulet;
    // Simulasyon hizli olsun diye kucuk frekanslar: 1 UART biti = 10 clock
    localparam CLK_HZ = 1_152_000;
    localparam BAUD   = 115_200;
    localparam DIV    = CLK_HZ / BAUD;
    localparam N_LED  = 4;

    reg  clk = 0;
    always #5 clk = ~clk;

    reg  btn = 1'b1;          // aktif dusuk buton, bosta 1
    reg  rx  = 1'b1;          // FPGA'nin RX'i (biz gonderiyoruz)
    wire tx;                  // FPGA'nin TX'i (biz okuyoruz)
    wire [N_LED-1:0] led;

    rulet_top #(
        .CLK_HZ(CLK_HZ), .BAUD(BAUD), .N_LED(N_LED),
        .ANIM_HZ(25_000),           // animasyon ~40 kat hizli
        .DEBOUNCE_MS(1)
    ) dut (
        .clk(clk), .pll_locked(1'b1), .btn_cevir(btn), .uart_rx(rx), .uart_tx(tx), .led(led)
    );

    // ---------------------------------------------------------------- UART gonder
    task gonder(input [7:0] b);
        integer i;
        begin
            rx = 1'b0; repeat (DIV) @(posedge clk);            // start
            for (i = 0; i < 8; i = i + 1) begin
                rx = b[i]; repeat (DIV) @(posedge clk);
            end
            rx = 1'b1; repeat (DIV) @(posedge clk);            // stop
        end
    endtask

    // ---------------------------------------------------------------- UART oku
    reg        ekrana_yaz = 1'b1;
    reg [7:0]  ch;
    reg [8*80-1:0] satir = 0;
    integer    hata = 0, cevirme = 0, sonuc_satiri = 0;
    integer    okunan_sayi;
    reg [8*80-1:0] son_hata_mesaji = 0;
    integer    yetersiz_goruldu = 0, gecersiz_goruldu = 0, bahis_yok_goruldu = 0;

    initial begin : uart_okuyucu
        integer i;
        forever begin
            @(negedge tx);
            repeat (DIV/2) @(posedge clk);
            for (i = 0; i < 8; i = i + 1) begin
                repeat (DIV) @(posedge clk);
                ch[i] = tx;
            end
            repeat (DIV) @(posedge clk);
            if (tx !== 1'b1) begin
                $display("\nHATA: stop biti yanlis"); hata = hata + 1;
            end
            if (ekrana_yaz) $write("%c", ch);
            if (ch == 8'h0A || ch == 8'h0D) begin
                satir_kontrol(satir);
                satir = 0;
            end else
                satir = {satir[8*79-1:0], ch};
        end
    end

    // yazilan satirlari kontrol et
    task satir_kontrol(input [8*80-1:0] s);
        begin
            if ($sscanf(s, ">>> Sayi: %d", okunan_sayi) == 1) begin
                sonuc_satiri = sonuc_satiri + 1;
                if (okunan_sayi != dut.u_oyun.sayi) begin
                    $display("\nHATA: ekrandaki sayi %0d, FPGA'daki %0d", okunan_sayi, dut.u_oyun.sayi);
                    hata = hata + 1;
                end
            end
            if ($sscanf(s, "Yetersiz %s", son_hata_mesaji) == 1) yetersiz_goruldu  = yetersiz_goruldu + 1;
            if ($sscanf(s, "Gecersiz %s", son_hata_mesaji) == 1)  gecersiz_goruldu  = gecersiz_goruldu + 1;
            if ($sscanf(s, "Once bahis %s", son_hata_mesaji) == 1) bahis_yok_goruldu = bahis_yok_goruldu + 1;
        end
    endtask

    // ---------------------------------------------------------------- referans model
    function kirmizi_mi(input [5:0] n);
        case (n)
            1,3,5,7,9,12,14,16,18,19,21,23,25,27,30,32,34,36: kirmizi_mi = 1;
            default: kirmizi_mi = 0;
        endcase
    endfunction

    function [15:0] beklenen_kazanc(input [5:0] n, input [6:0] b);
        reg yesil;
        begin
            yesil = (n == 0);
            beklenen_kazanc = 0;
            if (b[0] && !yesil &&  kirmizi_mi(n))     beklenen_kazanc = beklenen_kazanc + 20; // K
            if (b[1] && !yesil && !kirmizi_mi(n))     beklenen_kazanc = beklenen_kazanc + 20; // S
            if (b[2] && !yesil &&  n[0])              beklenen_kazanc = beklenen_kazanc + 20; // T
            if (b[3] && !yesil && !n[0])              beklenen_kazanc = beklenen_kazanc + 20; // C
            if (b[4] && n >= 1  && n <= 18)           beklenen_kazanc = beklenen_kazanc + 20; // 1-18
            if (b[5] && n >= 19 && n <= 36)           beklenen_kazanc = beklenen_kazanc + 20; // 19-36
            if (b[6] && yesil)                        beklenen_kazanc = beklenen_kazanc + 360; // Y
        end
    endfunction

    function [15:0] tutar_hesapla(input [6:0] b);
        tutar_hesapla = 10 * (b[0]+b[1]+b[2]+b[3]+b[4]+b[5]+b[6]);
    endfunction

    // FPGA'nin ic durumunu izleyerek bakiyeyi kontrol et
    localparam S_BEKLE = 1, S_DON_BASLA = 4, S_HESAP = 7;
    reg [15:0] onceki_bakiye, beklenen_bakiye;
    reg        hesap_kontrol = 0;
    integer    histogram [0:36];
    integer    k;
    initial for (k = 0; k < 37; k = k + 1) histogram[k] = 0;

    always @(negedge clk) begin
        if (hesap_kontrol) begin
            hesap_kontrol <= 0;
            if (dut.u_oyun.bakiye !== beklenen_bakiye) begin
                $display("\nHATA: sayi=%0d bahis=%b bakiye %0d, beklenen %0d",
                         dut.u_oyun.sayi, dut.u_oyun.bahis, dut.u_oyun.bakiye, beklenen_bakiye);
                hata = hata + 1;
            end
        end
        if (dut.u_oyun.durum == S_BEKLE)
            onceki_bakiye <= dut.u_oyun.bakiye;
        if (dut.u_oyun.durum == S_DON_BASLA &&
            dut.u_oyun.bakiye !== onceki_bakiye - tutar_hesapla(dut.u_oyun.bahis)) begin
            $display("\nHATA: bahis tutari dusulmedi");
            hata = hata + 1;
        end
        if (dut.u_oyun.durum == S_HESAP) begin
            cevirme = cevirme + 1;
            if (dut.u_oyun.sayi > 36) begin
                $display("\nHATA: sayi 36'dan buyuk: %0d", dut.u_oyun.sayi); hata = hata + 1;
            end else
                histogram[dut.u_oyun.sayi] = histogram[dut.u_oyun.sayi] + 1;
            beklenen_bakiye <= dut.u_oyun.bakiye + beklenen_kazanc(dut.u_oyun.sayi, dut.u_oyun.bahis);
            hesap_kontrol   <= 1;
        end
    end

    // ---------------------------------------------------------------- yardimcilar
    task bekle_hazir;   // FPGA tus beklemeye donene kadar bekle
        begin
            @(negedge clk);
            while (dut.u_oyun.durum != S_BEKLE) @(negedge clk);
            repeat (50) @(posedge clk);
        end
    endtask

    task tus(input [7:0] b);
        begin gonder(b); repeat (5) @(posedge clk); bekle_hazir; end
    endtask

    task buton_bas;     // ziplamali (bounce) buton basisi
        integer i;
        begin
            for (i = 0; i < 6; i = i + 1) begin
                btn = ~btn; repeat (37) @(posedge clk);
            end
            btn = 1'b0; repeat (3000) @(posedge clk);       // basili tut
            for (i = 0; i < 4; i = i + 1) begin
                btn = ~btn; repeat (23) @(posedge clk);
            end
            btn = 1'b1; repeat (3000) @(posedge clk);
            bekle_hazir;
        end
    endtask

    task bahis_ayarla(input [6:0] m);
        begin
            tus("x");
            if (m[0]) tus("k");
            if (m[1]) tus("s");
            if (m[2]) tus("t");
            if (m[3]) tus("c");
            if (m[4]) tus("a");
            if (m[5]) tus("b");
            if (m[6]) tus("y");
        end
    endtask

    // ---------------------------------------------------------------- senaryo
    integer n, kapsanan, seed;
    reg [6:0] maske;
    reg       kazanma_ledi_goruldu;
    initial begin
        seed = 12345;
        kazanma_ledi_goruldu = 0;
        bekle_hazir;

`ifdef DALGA
        // Dalga modu (-DDALGA): sinyalleri rulet.vcd dosyasina kaydet,
        // GTKWave ile acilir. Dosya buyumesin diye sadece TEST 1-3 calisir.
        $dumpfile("rulet.vcd");
        $dumpvars(1, tb_rulet);                // clk, rx, tx, btn, led
        $dumpvars(1, dut.u_oyun);              // durum, bahis, bakiye, sayi...
        $dumpvars(1, dut.u_anim);              // animasyon
`endif
        $display("\n\n----- TEST 1: gecersiz tus ve bahissiz cevirme -----");
        tus("Q");
        tus(" ");

        $display("\n\n----- TEST 2: K + T + A (buyuk/kucuk harf) ve Enter -----");
        tus("k"); tus("T"); tus("a");
        tus(8'h0D);

        $display("\n\n----- TEST 3: sadece yesil, karttaki butonla cevir -----");
        bahis_ayarla(7'b1000000);
        buton_bas;
`ifdef DALGA
        $display("\n\nDalga modu: TEST 1-3 bitti, rulet.vcd yazildi. (Hata sayisi: %0d)", hata);
        $finish;
`endif

        $display("\n\n----- TEST 4: yardim ve sifirlama -----");
        tus("?");
        tus("r");

        $display("\n\n----- TEST 5: 7 bahis birden, bakiye bitene kadar -----");
        bahis_ayarla(7'b1111111);
        while (dut.u_oyun.bakiye >= 70) tus(" ");
        tus(" ");     // burada "Yetersiz bakiye" bekleniyor

        $display("\n\n----- TEST 6: 200 rastgele cevirme (ekrana yazilmadan) -----");
        ekrana_yaz = 0;
        for (n = 0; n < 200; n = n + 1) begin
            if (dut.u_oyun.bakiye < 100) tus("r");
            maske = $random(seed);
            if (maske == 0) maske = 7'b0000001;
            bahis_ayarla(maske);
            // insan gibi: cevirmeden once rastgele sure bekle
            repeat (({$random(seed)} % 20000) + 1) @(posedge clk);
            tus(" ");
            if (dut.u_oyun.led_mod == 2) kazanma_ledi_goruldu = 1;
            if (n % 20 == 19) $display("  %0d cevirme tamam", n + 1);
        end
        ekrana_yaz = 1;

        // ---------------------------------------------------- ozet
        kapsanan = 0;
        for (k = 0; k < 37; k = k + 1) if (histogram[k] > 0) kapsanan = kapsanan + 1;
        $display("\n================ OZET ================");
        $display("Toplam cevirme        : %0d", cevirme);
        $display("Ekranda sonuc satiri  : %0d", sonuc_satiri);
        $display("Gelen farkli sayi     : %0d / 37", kapsanan);
        $write  ("Histogram (0..36)     :");
        for (k = 0; k < 37; k = k + 1) $write(" %0d", histogram[k]);
        $display("");
        $display("Gecersiz tus mesaji   : %0d", gecersiz_goruldu);
        $display("Bahis yok mesaji      : %0d", bahis_yok_goruldu);
        $display("Yetersiz bakiye mesaji: %0d", yetersiz_goruldu);
        $display("Kazanma LED modu      : %0d", kazanma_ledi_goruldu);
        if (sonuc_satiri != cevirme) begin $display("HATA: sonuc satiri sayisi tutmuyor"); hata = hata + 1; end
        if (gecersiz_goruldu  == 0) begin $display("HATA: gecersiz tus mesaji yok");  hata = hata + 1; end
        if (bahis_yok_goruldu == 0) begin $display("HATA: bahis yok mesaji yok");     hata = hata + 1; end
        if (yetersiz_goruldu  == 0) begin $display("HATA: yetersiz bakiye mesaji yok"); hata = hata + 1; end
        if (hata == 0) $display("SONUC: TUM TESTLER GECTI");
        else           $display("SONUC: %0d HATA", hata);
        $finish;
    end

    // LED'ler donerken tek bir isik olmali
    always @(negedge clk)
        if (dut.u_oyun.led_mod == 1 && dut.u_anim.calisiyor &&
            (led == 0 || (led & (led - 1)) != 0)) begin
            $display("\nHATA: animasyonda LED deseni %b", led); hata = hata + 1;
        end

    // emniyet: sonsuza kadar takilirsa
    initial begin #2_000_000_000; $display("\nHATA: zaman asimi"); $finish; end
endmodule
