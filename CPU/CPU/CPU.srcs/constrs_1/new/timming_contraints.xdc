create_clock -name clk_i -period 21.000 [get_ports clk_i]
set_clock_uncertainty 0.200 [get_clocks clk_i]
