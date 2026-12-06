// ============================================================================
// rulet_top.v  -  FPGA RULET MASASI  (Kuantek TriPi / Efinix Trion T20)
// ----------------------------------------------------------------------------
// UST (TOP) MODUL. Efinity projesinde "Top Module" olarak bunu secin.
//
// TriPi baglantilari (Interface Designer'da tanimli: rulet.peri.xml)
//   clk        : PLL cikisi, 25 MHz. Kartin 50 MHz osilatoru pin 75'e bagli,
//                bu pin sadece PLL'e girebildigi icin arada PLL var.
//   pll_locked : PLL kilitlendi (1 olana kadar devre resette bekler)
//   btn_cevir  : BTN1, pin 78   (basinca 0)
//   uart_rx    : pin 142  <- FT4232 C kanali (bilgisayardan gelen)
//   uart_tx    : pin 140  -> FT4232 C kanali (bilgisayara giden)
//   led[0..3]  : LED1 pin 74, LED2 pin 136, LED3 pin 79, LED4 pin 80
//                (transistorle suruluyor: 1 verince yanar)
//
// Ayarlar (asagidaki parametreler):
//   CLK_HZ         : clk frekansi. YANLIS OLURSA TERMINALDE ANLAMSIZ
//                    KARAKTERLER CIKAR.
//   N_LED          : kullanilacak LED sayisi (en az 2)
//   LED_ACTIVE_LOW : LED 0 verince yaniyorsa 1 yapin
//   BTN_ACTIVE_LOW : buton basilinca 0 veriyorsa 1 birakin
// ============================================================================
module rulet_top #(
    parameter CLK_HZ         = 25_000_000,
    parameter BAUD           = 115_200,
    parameter N_LED          = 4,
    parameter LED_ACTIVE_LOW = 0,
    parameter BTN_ACTIVE_LOW = 1,
    // asagidakiler sadece simulasyonu hizlandirmak icin; kartta degistirmeyin
    parameter ANIM_HZ        = CLK_HZ,
    parameter DEBOUNCE_MS    = 20
)(
    input  wire             clk,
    input  wire             pll_locked,
    input  wire             btn_cevir,
    input  wire             uart_rx,
    output wire             uart_tx,
    output wire [N_LED-1:0] led
);
    localparam N_MSG = 64;

    // ------------------------------------------------------------ guc acilis reseti
    // PLL kilitlenene kadar ve sonrasinda 8 clock boyunca reset aktif
    reg [3:0] por = 4'd0;
    wire      rst = !por[3];
    always @(posedge clk)
        if (!pll_locked)  por <= 4'd0;
        else if (!por[3]) por <= por + 4'd1;

    // ------------------------------------------------------------ UART
    wire [7:0] rx_data;
    wire       rx_valid;
    wire [7:0] tx_data;
    wire       tx_valid, tx_ready;

    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_rx (
        .clk(clk), .rst(rst), .rx(uart_rx), .data(rx_data), .valid(rx_valid)
    );

    uart_tx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_tx (
        .clk(clk), .rst(rst), .data(tx_data), .valid(tx_valid),
        .ready(tx_ready), .tx(uart_tx)
    );

    // ------------------------------------------------------------ buton
    wire btn_basildi;
    buton_debounce #(.CLK_HZ(CLK_HZ), .MS(DEBOUNCE_MS), .ACTIVE_LOW(BTN_ACTIVE_LOW)) u_btn (
        .clk(clk), .btn_in(btn_cevir), .basildi(btn_basildi)
    );

    // ------------------------------------------------------------ rastgele sayi
    wire [15:0] rnd;
    lfsr16 u_lfsr (.clk(clk), .q(rnd));

    // ------------------------------------------------------------ cark animasyonu
    wire             anim_baslat, anim_calisiyor, anim_adim, anim_bitti;
    wire [N_LED-1:0] anim_desen;
    cark_animasyon #(.CLK_HZ(ANIM_HZ), .N_LED(N_LED)) u_anim (
        .clk(clk), .rst(rst), .baslat(anim_baslat),
        .calisiyor(anim_calisiyor), .adim(anim_adim), .bitti(anim_bitti),
        .desen(anim_desen)
    );

    // ------------------------------------------------------------ oyun + mesajlar
    wire                 yaz_baslat, yaz_bitti;
    wire [8*N_MSG-1:0]   metin;
    wire [1:0]           led_mod;

    rulet_oyun #(.N_MSG(N_MSG)) u_oyun (
        .clk(clk), .rst(rst),
        .rx_data(rx_data), .rx_valid(rx_valid),
        .btn_cevir(btn_basildi), .rnd(rnd),
        .yaz_baslat(yaz_baslat), .metin(metin), .yaz_bitti(yaz_bitti),
        .anim_baslat(anim_baslat), .anim_adim(anim_adim), .anim_bitti(anim_bitti),
        .led_mod(led_mod)
    );

    uart_yazici #(.N(N_MSG)) u_yazici (
        .clk(clk), .rst(rst), .baslat(yaz_baslat), .metin(metin), .bitti(yaz_bitti),
        .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready)
    );

    // ------------------------------------------------------------ LED'ler
    // 8 Hz'lik bir tik ureterek yanip sonme efektleri
    localparam [27:0] TIK = CLK_HZ / 8;
    reg [27:0] tik_sayac = 28'd0;
    reg [2:0]  faz = 3'd0;
    always @(posedge clk) begin
        if (tik_sayac >= TIK - 1) begin
            tik_sayac <= 28'd0;
            faz       <= faz + 3'd1;
        end else
            tik_sayac <= tik_sayac + 28'd1;
    end
    wire hizli = faz[0];    // ~4 Hz
    wire yavas = faz[2];    // ~1 Hz

    reg [N_LED-1:0] led_ic;
    always @(*) begin
        case (led_mod)
            2'd0:    led_ic = {{(N_LED-1){1'b0}}, yavas};   // bekliyor: LED0 yavas yanip soner
            2'd1:    led_ic = anim_desen;                    // donuyor: kayan isik
            2'd2:    led_ic = {N_LED{hizli}};                // kazandi: hepsi hizli yanip soner
            default: led_ic = {N_LED{1'b0}};                 // kaybetti: hepsi soner
        endcase
    end

    assign led = LED_ACTIVE_LOW ? ~led_ic : led_ic;
endmodule
