// Copyright 2025 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: mage_wrapper.sv
// Author: Alessio Naclerio
// Date: 26/02/2025
// Description: Top entity for Mage encompassing the SpM, multi-channel AXI arbiter, and the CGRA

module mage_wrapper
  import agu_pkg::*;
  import xbar_pkg::*;
  import pea_pkg::*;
  import reg_pkg::*;
#(
    parameter int unsigned NumChannels            = 2,
    parameter bit          AllowExternalSpmInExec = 1'b0
) (
    input  logic                            clk_i,
    input  logic                            rst_n_i,
    // Parallel 32-bit external memory-stream channels (CSR + SpM unified)
    input  logic [NumChannels-1:0]          ext_req_i,
    input  logic [NumChannels-1:0]          ext_we_i,
    input  logic [NumChannels-1:0][   3:0]  ext_strb_i,
    input  logic [NumChannels-1:0][  31:0]  ext_addr_i,
    input  logic [NumChannels-1:0][  31:0]  ext_wdata_i,
    output logic [NumChannels-1:0]          ext_gnt_o,
    output logic [NumChannels-1:0]          ext_rvalid_o,
    output logic [NumChannels-1:0][  31:0]  ext_rdata_o,
    output logic [NumChannels-1:0]          ext_err_o,
    // Interrupt
    output logic                            mage_intr_o
);
%if dae_cgra == 1:
  // Mage FSM state and SpM layout config
  state_t                                                  state;
  logic   [            2:0]                                reg_block_size;
  logic   [  N_STREAMS-1:0]                                reg_stream_xor_mode;
  ////////////////////////////////////////////////////////////////
  //                AGU signals to Data Memory                  //
  ////////////////////////////////////////////////////////////////
  logic   [            N_BANKS-1:0]                        agu_dmem_req;
  logic   [            N_BANKS-1:0]                        agu_dmem_we;
  logic   [            N_BANKS-1:0][$clog2(BANK_SIZE)-1:0] agu_dmem_addr;
  logic   [            N_BANKS-1:0][           N_BITS-1:0] agu_dmem_wdata;
  logic   [            N_BANKS-1:0][           N_BITS-1:0] agu_dmem_rdata;
  ////////////////////////////////////////////////////////////////
  //               Decoded signals to Data Memory               //
  ////////////////////////////////////////////////////////////////
  logic   [            N_BANKS-1:0]                        dmem_req;
  logic   [            N_BANKS-1:0]                        dmem_we;
  logic   [            N_BANKS-1:0][3:0]                   dmem_be;
  logic   [            N_BANKS-1:0][$clog2(BANK_SIZE)-1:0] dmem_addr;
  logic   [            N_BANKS-1:0][           N_BITS-1:0] dmem_wdata;
  logic   [            N_BANKS-1:0][           N_BITS-1:0] dmem_rdata;
%endif
  ////////////////////////////////////////////////////////////////
  //                 Internal CSR reg_intf                      //
  ////////////////////////////////////////////////////////////////
  reg_req_t                                                reg_req;
  reg_rsp_t                                                reg_rsp;

  ////////////////////////////////////////////////////////////////
  //                            Mage                            //
  ////////////////////////////////////////////////////////////////
  mage_top mage_top_inst (
      .clk_i(clk_i),
      .rst_n_i(rst_n_i),
      .state_o(state),
      .reg_block_size_o(reg_block_size),
      .reg_stream_xor_mode_o(reg_stream_xor_mode),
      .dmem_req_o(agu_dmem_req),
      .dmem_we_o(agu_dmem_we),
      .dmem_addr_o(agu_dmem_addr),
      .dmem_wdata_o(agu_dmem_wdata),
      .dmem_rdata_i(agu_dmem_rdata),
      .mage_intr_o(mage_intr_o),
      .reg_req_i(reg_req),
      .reg_rsp_o(reg_rsp)
  );

%if dae_cgra == 1:
  ////////////////////////////////////////////////////////////////
  //                        Internal SpM                        //
  ////////////////////////////////////////////////////////////////
  data_memory data_memory_inst (
      .clk_i(clk_i),
      .rst_n_i(rst_n_i),
      .dmem_set_retentive_i(1'b0),
      .dmem_req_i(dmem_req),
      .dmem_be_i(dmem_be),
      .dmem_we_i(dmem_we),
      .dmem_addr_i(dmem_addr),
      .dmem_wdata_i(dmem_wdata),
      .dmem_rdata_o(dmem_rdata)
  );

  ////////////////////////////////////////////////////////////////
  //          Multi-Channel Address Decoder & Arbiter           //
  ////////////////////////////////////////////////////////////////
  mage_axi_arbiter #(
      .NumChannels           (NumChannels),
      .AllowExternalSpmInExec(AllowExternalSpmInExec)
  ) mage_axi_arbiter_inst (
      .clk_i                (clk_i),
      .rst_n_i              (rst_n_i),
      .state_i              (state),
      .reg_block_size_i     (reg_block_size),
      .reg_stream_xor_mode_i(reg_stream_xor_mode),
      .agu_dmem_req_i       (agu_dmem_req),
      .agu_dmem_we_i        (agu_dmem_we),
      .agu_dmem_addr_i      (agu_dmem_addr),
      .agu_dmem_wdata_i     (agu_dmem_wdata),
      .agu_dmem_rdata_o     (agu_dmem_rdata),
      .dmem_req_o           (dmem_req),
      .dmem_we_o            (dmem_we),
      .dmem_be_o            (dmem_be),
      .dmem_addr_o          (dmem_addr),
      .dmem_wdata_o         (dmem_wdata),
      .dmem_rdata_i         (dmem_rdata),
      .reg_req_o            (reg_req),
      .reg_rsp_i            (reg_rsp),
      .ext_req_i            (ext_req_i),
      .ext_we_i             (ext_we_i),
      .ext_strb_i           (ext_strb_i),
      .ext_addr_i           (ext_addr_i),
      .ext_wdata_i          (ext_wdata_i),
      .ext_gnt_o            (ext_gnt_o),
      .ext_rvalid_o         (ext_rvalid_o),
      .ext_rdata_o          (ext_rdata_o),
      .ext_err_o            (ext_err_o)
  );
%endif

endmodule : mage_wrapper
