# FPGA Rulet Masası

Kuantek TriPi kartı (Efinix Trion T20) üzerinde, tamamı Verilog ile yazılmış bir rulet masası.
Bahisler bilgisayardaki seri port terminalinden girilir (kırmızı, siyah, tek, çift, 1-18, 19-36, yeşil). Çark kartın LED'lerinde döner. Sonuç ve bakiye terminale yazılır.

```
Bahisler: K - T - A - - | Tutar: 30 | Bakiye: 100
>
Cark donuyor .....................
>>> Sayi: 25  KIRMIZI  TEK  19-36
    Kazanan bahisler: K T
    Yatirilan: 30  Geri alinan: 40  => KAZANDINIZ!
```

- **Ayrıntılı açıklama, kurulum ve oynanış:** [rulet_fpga/README.md](rulet_fpga/README.md)
- **Verilog kaynakları:** [rulet_fpga/src](rulet_fpga/src)
- **Testbench:** [rulet_fpga/sim](rulet_fpga/sim) (Icarus Verilog, 206 çevirme otomatik kontrol)
- **Efinity projesi:** [efinity_proje/rulet.xml](efinity_proje/rulet.xml) (pinler ve PLL `rulet.peri.xml` içinde)

Derleme çıktıları depoda yok. Efinity'de `efinity_proje/rulet.xml` açılıp **Compile** ile `outflow/rulet.hex` üretilir.
Not: Efinity, yolunda Türkçe karakter olan klasörlerde (ör. "Masaüstü") çalışmıyor. Projeyi `C:\FPGA\` gibi bir yere klonlayın.
