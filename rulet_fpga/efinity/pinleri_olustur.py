# =============================================================================
# pinleri_olustur.py  -  TriPi (T20Q144) icin Interface Designer dosyasini
#                        (rulet.peri.xml) otomatik olusturur.
# Pin numaralari Kuantek TriPi T20 R1.0 semasindan alindi.
#
# Calistirma (Efinity ortaminda):
#   call C:\Efinity\2024.1\bin\setup.bat
#   python pinleri_olustur.py <proje_klasoru>
# =============================================================================
import os
import sys
import pprint

sys.path.append(os.environ["EFXPT_HOME"] + "/bin")
from api_service.design import DesignAPI

proje_klasoru = sys.argv[1] if len(sys.argv) > 1 else "."

design = DesignAPI(False)
design.create("rulet", "T20Q144", proje_klasoru, overwrite=True)

# --- 3.3 V I/O bankalari (karttaki ayarla ayni)
for bank in ["1A", "1B", "1C_1D", "1E", "3A", "3B_3C", "3D", "3E", "4A", "4B"]:
    design.set_device_property(bank, "VOLTAGE", "3.3", "IOBANK")

# --- Butonlar ve UART (girisler)
design.create_input_gpio("btn_cevir")
design.assign_pkg_pin("btn_cevir", "78")            # BTN1 (10k pull-up, basinca 0)
design.set_property("btn_cevir", "PULL_OPTION", "WEAK_PULLUP")

design.create_input_gpio("uart_rx")
design.assign_pkg_pin("uart_rx", "142")             # RXD <- FT4232 C kanali
design.set_property("uart_rx", "PULL_OPTION", "WEAK_PULLUP")

# --- Cikislar
design.create_output_gpio("uart_tx")
design.assign_pkg_pin("uart_tx", "140")             # TXD -> FT4232 C kanali

design.create_output_gpio("led", 3, 0)
design.assign_pkg_pin("led[0]", "74")               # LED1
design.assign_pkg_pin("led[1]", "136")              # LED2
design.assign_pkg_pin("led[2]", "79")               # LED3
design.assign_pkg_pin("led[3]", "80")               # LED4

# --- Clock: 50 MHz osilator (pin 75, GPIOR_157_PLLIN) -> PLL -> clk (25 MHz)
design.create_pll_input_clock_gpio("clk_50m")
design.assign_pkg_pin("clk_50m", "75")

design.create_block("pll0", block_type="PLL")
design.assign_resource("pll0", "PLL_BR0", "PLL")
design.set_property("pll0", {
    "REFCLK_SOURCE": "EXTERNAL",
    "EXT_CLK":       "EXT_CLK1",                    # GPIOR_157 = PLL_BR0'in 2. harici girisi
    "REFCLK_FREQ":   "50.0",
    "LOCKED_PIN":    "pll_locked",
    "CLKOUT0_EN":    "1",
    "CLKOUT0_PIN":   "clk",
}, block_type="PLL")

print("PLL referans clock:")
pprint.pprint(design.trace_ref_clock("pll0", block_type="PLL"))

sonuclar = design.auto_calc_pll_clock("pll0", {"CLKOUT0_FREQ": "25"})
print("PLL ayari:")
pprint.pprint(sonuclar[0] if sonuclar else "BULUNAMADI")
pprint.pprint(design.get_property("pll0", ["M", "N", "O", "CLKOUT0_DIV", "CLKOUT0_FREQ", "EXT_CLK"], block_type="PLL"))

if not design.check_design():
    print("UYARI: check_design hata buldu")
design.generate(enable_bitstream=True)
design.save()
print("TAMAM:", os.path.join(proje_klasoru, "rulet.peri.xml"))
