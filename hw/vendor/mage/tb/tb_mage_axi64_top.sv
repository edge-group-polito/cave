// Copyright 2026 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: tb_mage_axi64_top.sv
// Description: 64-bit AXI4 testbench wrapper for verifying NumChannels = 2 parallel
//              SpM + CSR access and 1 beat/cycle burst throughput in Verilator.

`include "axi/typedef.svh"

`AXI_TYPEDEF_ALL_CT(tb_axi64, tb_axi64_req_t, tb_axi64_rsp_t, logic [31:0], logic [3:0],
                    logic [63:0], logic [7:0], logic [0:0])

module tb_mage_axi64_top (
    input  logic        clk_i,
    input  logic        rst_ni,
    // Flattened AXI4 Slave Interface (64-bit data, 32-bit addr, 4-bit ID)
    input  logic        aw_valid_i,
    output logic        aw_ready_o,
    input  logic [31:0] aw_addr_i,
    input  logic [ 3:0] aw_id_i,
    input  logic [ 7:0] aw_len_i,
    input  logic [ 2:0] aw_size_i,
    input  logic [ 1:0] aw_burst_i,

    input  logic        w_valid_i,
    output logic        w_ready_o,
    input  logic [63:0] w_data_i,
    input  logic [ 7:0] w_strb_i,
    input  logic        w_last_i,

    output logic       b_valid_o,
    input  logic       b_ready_i,
    output logic [3:0] b_id_o,
    output logic [1:0] b_resp_o,

    input  logic        ar_valid_i,
    output logic        ar_ready_o,
    input  logic [31:0] ar_addr_i,
    input  logic [ 3:0] ar_id_i,
    input  logic [ 7:0] ar_len_i,
    input  logic [ 2:0] ar_size_i,
    input  logic [ 1:0] ar_burst_i,

    output logic        r_valid_o,
    input  logic        r_ready_i,
    output logic [63:0] r_data_o,
    output logic [ 3:0] r_id_o,
    output logic [ 1:0] r_resp_o,
    output logic        r_last_o,

    output logic mage_intr_o
);

  tb_axi64_req_t axi_req;
  tb_axi64_rsp_t axi_rsp;

  always_comb begin
    axi_req          = '0;
    axi_req.aw_valid = aw_valid_i;
    axi_req.aw.addr  = aw_addr_i;
    axi_req.aw.id    = aw_id_i;
    axi_req.aw.len   = aw_len_i;
    axi_req.aw.size  = aw_size_i;
    axi_req.aw.burst = aw_burst_i;

    axi_req.w_valid  = w_valid_i;
    axi_req.w.data   = w_data_i;
    axi_req.w.strb   = w_strb_i;
    axi_req.w.last   = w_last_i;

    axi_req.b_ready  = b_ready_i;

    axi_req.ar_valid = ar_valid_i;
    axi_req.ar.addr  = ar_addr_i;
    axi_req.ar.id    = ar_id_i;
    axi_req.ar.len   = ar_len_i;
    axi_req.ar.size  = ar_size_i;
    axi_req.ar.burst = ar_burst_i;

    axi_req.r_ready  = r_ready_i;
  end

  assign aw_ready_o = axi_rsp.aw_ready;
  assign w_ready_o  = axi_rsp.w_ready;
  assign b_valid_o  = axi_rsp.b_valid;
  assign b_id_o     = axi_rsp.b.id;
  assign b_resp_o   = axi_rsp.b.resp;
  assign ar_ready_o = axi_rsp.ar_ready;
  assign r_valid_o  = axi_rsp.r_valid;
  assign r_data_o   = axi_rsp.r.data;
  assign r_id_o     = axi_rsp.r.id;
  assign r_resp_o   = axi_rsp.r.resp;
  assign r_last_o   = axi_rsp.r.last;

  mage_axi_wrapper #(
      .AxiAddrWidth(32),
      .AxiDataWidth(64),
      .AxiIdWidth  (4),
      .AxiUserWidth(1),
      .MaxTrans    (4),
      .axi_req_t   (tb_axi64_req_t),
      .axi_rsp_t   (tb_axi64_rsp_t)
  ) i_dut (
      .clk_i      (clk_i),
      .rst_ni     (rst_ni),
      .axi_req_i  (axi_req),
      .axi_rsp_o  (axi_rsp),
      .mage_intr_o(mage_intr_o)
  );

endmodule : tb_mage_axi64_top
