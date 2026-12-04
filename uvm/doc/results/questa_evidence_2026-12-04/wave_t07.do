# Local evidence: waves for test fifo_test_read_when_empty (T07), signals of the DUT
add wave -divider "T07 read when empty"
add wave -noupdate -label clk /tb_top/dut/clk
add wave -noupdate -label rst_n /tb_top/dut/rst_n
add wave -noupdate -label wr_en /tb_top/dut/wr_en
add wave -noupdate -label rd_en /tb_top/dut/rd_en
add wave -noupdate -label empty /tb_top/dut/empty
add wave -noupdate -label full /tb_top/dut/full
add wave -noupdate -radix unsigned -label rd_ptr /tb_top/dut/rd_ptr
add wave -noupdate -radix unsigned -label count /tb_top/dut/count
add wave -noupdate -radix hex -label data_out /tb_top/dut/data_out
add wave -divider "Checkers"
add wave -noupdate -label A05_NO_RD_WHEN_EMPTY_GB /tb_top/dut/sva_inst/A05_NO_RD_WHEN_EMPTY
add wave -noupdate -label A13_DOUT_HOLD_BB /tb_top/dut/sva_inst/A13_DOUT_HOLD
wave zoom range 0 110000
configure wave -namecolwidth 180
