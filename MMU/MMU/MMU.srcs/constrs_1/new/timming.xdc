create_clock -name clk -period 21.000 [get_ports clk]
set_clock_uncertainty 0.200 [get_clocks clk]
