// Copyright 2026 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: fpga_sram_wrapper.sv
// Description: Scratchpad bank of Mage on FPGA. Mage's data_memory instantiates
//              fpga_sram_wrapper under FPGA_SYNTHESIS, which mage-gen does not
//              generate: X-ALP's sram_wrapper (tc_sram_xilinx) stands in.

module fpga_sram_wrapper #(
    parameter int unsigned NumWords  = 32'd1024,
    parameter int unsigned DataWidth = 32'd32,
    // DEPENDENT PARAMETERS, DO NOT OVERWRITE!
    parameter int unsigned AddrWidth = (NumWords > 32'd1) ? $clog2(NumWords) : 32'd1
) (
    input  logic                   clk_i,
    input  logic                   rst_ni,
    input  logic                   req_i,
    input  logic                   we_i,
    input  logic [  AddrWidth-1:0] addr_i,
    input  logic [  DataWidth-1:0] wdata_i,
    input  logic [DataWidth/8-1:0] be_i,
    input  logic                   pwrgate_ni,
    output logic                   pwrgate_ack_no,
    input  logic                   set_retentive_ni,
    output logic [  DataWidth-1:0] rdata_o
);

  sram_wrapper #(
      .NumWords (NumWords),
      .DataWidth(DataWidth)
  ) u_sram_wrapper (
      .clk_i           (clk_i),
      .rst_ni          (rst_ni),
      .req_i           (req_i),
      .we_i            (we_i),
      .addr_i          (addr_i),
      .wdata_i         (wdata_i),
      .be_i            (be_i),
      .pwrgate_ni      (pwrgate_ni),
      .pwrgate_ack_no  (pwrgate_ack_no),
      .set_retentive_ni(set_retentive_ni),
      .rdata_o         (rdata_o)
  );

endmodule
