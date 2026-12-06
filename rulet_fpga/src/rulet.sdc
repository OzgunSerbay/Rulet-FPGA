# Zamanlama kisiti: clk = PLL cikisi, 25 MHz (periyot 40 ns)
# rulet_top.v icindeki CLK_HZ ile AYNI frekans olmali.
create_clock -period 40.000 -name clk [get_ports {clk}]
