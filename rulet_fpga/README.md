# FPGA Rulet Masası: Kuantek TriPi (Efinix Trion T20)

Bilgisayardaki seri port terminalinden bahis girilen, kartın LED'lerinde çarkın döndüğü, sonucu ve bakiyeyi terminale yazan bir rulet masası. Tamamı Verilog ile yazıldı. İşlemci veya hazır IP kullanılmadı.

## Nasıl oynanır

Terminalde tuşa basmak yeterli. Enter'a basmaya gerek yok, büyük/küçük harf fark etmez.

| Tuş | Bahis | Ödeme |
|---|---|---|
| `K` | Kırmızı | 1'e 1 |
| `S` | Siyah | 1'e 1 |
| `T` | Tek | 1'e 1 |
| `C` | Çift | 1'e 1 |
| `A` | 1–18 | 1'e 1 |
| `B` | 19–36 | 1'e 1 |
| `Y` | Yeşil (0) | 35'e 1 |
| `Enter`, `Boşluk` veya karttaki buton | Çarkı çevir | |
| `X` | Bahisleri temizle | |
| `R` | Oyunu sıfırla (bakiye 100) | |
| `?` | Yardım | |

- Her tuş o bahsi açar veya kapatır. Aynı anda birden fazla bahis seçilebilir.
- Her bahis 10 puandır. Oyun 100 puanla başlar.
- 0 gelirse yeşil dışındaki bütün bahisler kaybeder (gerçek rulet kuralı).

Örnek terminal çıktısı (simülasyondan alındı):

```
Bahisler: K S T C A B Y | Tutar: 70 | Bakiye: 100
>
Cark donuyor .....................
>>> Sayi: 25  KIRMIZI  TEK  19-36
    Kazanan bahisler: K T B
    Yatirilan: 70  Geri alinan: 60  => KAYBETTINIZ
```

LED'ler:
- **Bekliyor:** ilk LED yavaşça yanıp söner.
- **Dönüyor:** tek bir ışık LED'ler arasında dolaşır ve gittikçe yavaşlar (yaklaşık 3 saniye).
- **Kazandınız:** bütün LED'ler hızlı yanıp söner.
- **Kaybettiniz:** bütün LED'ler söner.

## Sistem yapısı

```
            +-----------+   karakter  +-------------+  mesaj   +-------------+  byte  +---------+
 PC  --RX-->|  uart_rx  |------------>|             |--------->| uart_yazici |------->| uart_tx |--TX--> PC
            +-----------+             |             |          +-------------+        +---------+
 Buton ---->| buton_    |--basildi--->| rulet_oyun  |
            | debounce  |             |  (durum     |--baslat->+----------------+
            +-----------+             |  makinesi,  |<-adim----| cark_animasyon |----> LED'ler
            +-----------+   rastgele  |  bakiye)    |<-bitti---+----------------+
            |  lfsr16   |------------>|             |
            +-----------+             +------+------+
                                             | sayi
                                      +------v------+
                                      | rulet_tablo |  (renk / tek-cift / aralik)
                                      +-------------+
```

| Dosya | Görevi |
|---|---|
| `src/rulet_top.v` | Üst modül: her şeyi birbirine bağlar, LED efektleri, açılış reseti |
| `src/rulet_oyun.v` | Oyunun beyni: durum makinesi, bahisler, bakiye, terminal mesajları |
| `src/rulet_tablo.v` | Bir sayının kırmızı/siyah/yeşil, tek/çift, 1-18/19-36 olduğunu bulur |
| `src/lfsr16.v` | 16 bitlik rastgele sayı üreteci |
| `src/cark_animasyon.v` | LED'lerde yavaşlayan dönme animasyonu |
| `src/uart_rx.v` / `src/uart_tx.v` | Seri port alıcı/verici (115200 baud, 8N1) |
| `src/uart_yazici.v` | Bir metni karakter karakter UART'a gönderir |
| `src/buton_debounce.v` | Buton zıplamasını temizler |
| `src/rulet.sdc` | Clock zamanlama kısıtı (25 MHz) |
| `efinity/pinleri_olustur.py` | Efinity Python API ile pin + PLL dosyasını (`rulet.peri.xml`) üretir |
| `sim/tb_rulet.v` | Testbench: oyunu otomatik oynar ve her sonucu kontrol eder |

### Rastgele sayı nasıl seçiliyor?
1. `lfsr16` her clock'ta yeni bir sözde-rastgele sayı üretir (saniyede milyonlarca kez).
2. Oyuncunun tuşa bastığı an tahmin edilemez, bu yüzden çarkın durduğu andaki LFSR değeri de tahmin edilemez.
3. LFSR'nin alt 6 biti 0..63 arasıdır. 37'den küçükse sayı odur. Değilse **16 clock sonra** yeniden denenir. Bu yönteme reddetme örneklemesi (rejection sampling) denir ve 37 sayının her birini eşit olasılıklı yapar.
   *Not:* Hemen bir sonraki clock'ta yeniden denemek hatalı olur. LFSR her clock'ta sadece 1 bit kaydığı için sonuçlar 18–31 arasına yığılır. Python ile LFSR'nin 65.535 durumunun hepsi denendi: hemen denemede bazı sayılar diğerlerinden 6,7 kat sık geliyor, 16 clock beklemede fark %5'in altında kalıyor.

## Efinity projesi (hazır)

Proje hazır, pinler atanmış ve derlenmiş durumda. Klasör yapısı:

```
C:\FPGA\Rulet-FPGA\
├─ efinity_proje\          <- Efinity projesi
│   ├─ rulet.xml           <- Efinity'de AÇILACAK dosya
│   ├─ rulet.peri.xml      <- pin + PLL ayarları (Interface Designer)
│   └─ outflow\rulet.hex   <- karta yüklenecek dosya (rulet.bit de var)
└─ rulet_fpga\
    ├─ src\                <- Verilog kodları + rulet.sdc
    ├─ sim\                <- testbench
    └─ efinity\pinleri_olustur.py  <- rulet.peri.xml'i yeniden üreten betik
```

> **Önemli:** Efinity, yolunda Türkçe karakter (ü, ş, ı, ğ...) olan klasörlerde çöküyor. Örneğin "Masaüstü" içinde çalışmaz. Projeyi Türkçe karakter olmayan bir klasörde tutun.

### Kartın bağlantıları (TriPi T20 R1.0 şemasından)

| Verilog portu | Karttaki karşılığı | FPGA pini | Not |
|---|---|---|---|
| `clk_50m` → PLL → `clk` | 50 MHz osilatör | 75 (GPIOR_157_PLLIN) | Bu pin sadece PLL'e girebiliyor. PLL 50 MHz'den 25 MHz `clk` üretir. |
| `pll_locked` | PLL kilit sinyali | – | PLL kilitlenene kadar devre resette bekler |
| `btn_cevir` | BTN1 | 78 | 10k pull-up, basınca 0 |
| `uart_rx` | FT4232 C kanalı (RXD) | 142 | bilgisayardan gelen |
| `uart_tx` | FT4232 C kanalı (TXD) | 140 | bilgisayara giden |
| `led[0..3]` | LED1, LED2, LED3, LED4 | 74, 136, 79, 80 | transistörle sürülüyor, 1 verince yanar |

Zamanlama: gereken 25 MHz, Efinity'nin hesabına göre devre 36,9 MHz'e kadar çalışabiliyor. Kaynak: 1611 / 19728 LE (%8).

### 1. Projeyi aç
1. Efinity → **File → Open Project** → `C:\FPGA\Rulet-FPGA\efinity_proje\rulet.xml`
2. İsterseniz **Compile** (▶) ile yeniden derleyin. Dosyalar zaten derlenmiş, `outflow\rulet.hex` hazır.

### 2. Karta yükle
1. Kartı USB ile bağlayın.
2. **Tools → Open Programmer**.
3. **USB Target**'ta kartı seçin. Görünmüyorsa FT4232'nin JTAG/SPI kanalı için Zadig ile sürücü kurmak gerekir (Efinix kılavuzundaki adım; hocanız da biliyordur).
4. **Image:** `outflow\rulet.hex`. **Programming Mode:** `SPI Active` (flash'a yazar, kalıcı) veya `.bit` ile `JTAG` (geçici).
5. **Start Program**. Yükleme bitince LED1 yavaşça yanıp sönmeye başlar.

### 3. Terminali aç
1. **Aygıt Yöneticisi → Bağlantı noktaları (COM ve LPT)**. FT4232 birkaç COM portu açar. UART **C kanalındadır**, genelde listedeki **üçüncü** port. Olmazsa diğerlerini deneyin.
2. **PuTTY:** Connection type **Serial**, port `COMx`, hız **115200**, 8 veri biti, parite yok, 1 stop biti, Flow control **None**. (Tera Term da olur. Arduino Serial Monitor uygun değil.)
3. `?` tuşuna basın, yardım ekranı gelir.

## Sorun giderme
| Belirti | Sebep / çözüm |
|---|---|
| Terminalde hiçbir şey yok | Yanlış COM portu, diğer portları deneyin. Programlama SPI ile yapıldıysa kartı bir kez çıkarıp takın. |
| Terminalde anlamsız karakterler | Hız 115200 değil, PuTTY ayarını kontrol edin. |
| Efinity açarken çöküyor / "map FAIL" | Proje yolunda Türkçe karakter var, `C:\FPGA` gibi bir yere taşıyın. |
| Pinleri değiştirmek gerekirse | Efinity'de **Tools → Open Interface Designer**, ya da `efinity\pinleri_olustur.py` betiğini düzenleyip çalıştırın (komut betiğin başında yazıyor). |

## Simülasyon (kart olmadan test)
[Icarus Verilog](https://bleyer.org/icarus/) kuruluysa:

```
cd sim
iverilog -g2005 -o sim.out tb_rulet.v ../src/*.v
vvp -n sim.out
```

Dalga şekli görmek için kısa mod (3 saniye sürer, sadece test 1-3, `rulet.vcd` yazar):

```
iverilog -g2005 -DDALGA -o dalga.out tb_rulet.v ../src/*.v
vvp -n dalga.out
C:\iverilog\gtkwave\bin\gtkwave.exe rulet.vcd
```

Testbench şunları yapar: geçersiz tuş, bahissiz çevirme, büyük/küçük harf, zıplayan butonla çevirme, yardım, sıfırlama, bakiye bitince "Yetersiz bakiye" ve **200 rastgele çevirme**. Her çevirmede kazancı kendi modeliyle hesaplayıp FPGA'nın bakiyesiyle karşılaştırır. Sonunda `SONUC: TUM TESTLER GECTI` yazmalı. Son çalıştırmanın çıktısı `sim/sim_log.txt` dosyasında. Simülasyon birkaç dakika sürer.

