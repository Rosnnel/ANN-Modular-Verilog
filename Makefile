.DEFAULT_GOAL := test
.PHONY: test demo
demo:
	python3 sim/demo.py

test: demo
	iverilog -g2012 -s ANNController_TB -o build/sim rtl/*.v sim/ANNController_TB.sv
	vvp build/sim
