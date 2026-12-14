// Copyright 2025 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: mage_axi_wrapper.sv
// Author: Lorenzo Romano
// Date: 02/02/2026
// Description: Unified native AXI4+ATOP top-level wrapper for Mage.
//              Converts a single external AXI4 bus of width AxiDataWidth (2^m bits)
//              into NumChannels = AxiDataWidth / 32 parallel 32-bit memory-stream
//              channels routed to both SpM banks and CSR registers.

`include "axi/typedef.svh"

/// Default AXI payload definitions when instantiated standalone without type overrides
`AXI_TYPEDEF_ALL_CT(default_axi, default_axi_req_t, default_axi_rsp_t, logic [31:0], logic [0:0],
                    logic [31:0], logic [3:0], logic [0:0])

/// Unified native AXI4+ATOP slave wrapper for Mage CGRA (CSR + SpM).
module mage_axi_wrapper #(
    /// AXI Address Width
    parameter int unsigned AxiAddrWidth           = 32,
    /// AXI Data Width (must be a power of two >= 32)
    parameter int unsigned AxiDataWidth           = 32,
    /// AXI ID Width (minimum 1 to avoid negative vector ranges)
    parameter int unsigned AxiIdWidth             = 1,
    /// AXI User Width
    parameter int unsigned AxiUserWidth           = 1,
    /// Maximum outstanding transactions / response buffer depth (must be >= 2 for 1 beat/cycle reads)
    parameter int unsigned MaxTrans               = 4,
    /// Allow external SpM access during EXEC state (1 = disjoint-bank double buffering, 0 = backpressure)
    parameter bit          AllowExternalSpmInExec = 1'b0,
    /// The request struct of the AXI port
    parameter type         axi_req_t              = default_axi_req_t,
    /// The response struct of the AXI port
    parameter type         axi_rsp_t              = default_axi_rsp_t
) (
    /// Clock input
    input  logic     clk_i,
    /// Asynchronous reset, active low
    input  logic     rst_ni,
    /// Unified AXI4+ATOP slave interface (SpM + CSR), request input
    input  axi_req_t axi_req_i,
    /// Unified AXI4+ATOP slave interface (SpM + CSR), response output
    output axi_rsp_t axi_rsp_o,
    /// Mage interrupt output
    output logic     mage_intr_o
);

  localparam int unsigned NumChannels = AxiDataWidth / 32;
  localparam int unsigned BufDepth    = (MaxTrans >= 2) ? MaxTrans : 2;

`ifndef SYNTHESIS
  initial begin
    if (AxiDataWidth < 32 || (AxiDataWidth & (AxiDataWidth - 1)) != 0) begin
      $fatal(1, "mage_axi_wrapper: AxiDataWidth (%0d) must be a power of 2 >= 32", AxiDataWidth);
    end
  end
`endif

  /////////////////////////////////////////////////
  //  Parallel 32-bit Memory Channels (PC -> HW) //
  /////////////////////////////////////////////////
  logic [NumChannels-1:0]       mem_req;
  logic [NumChannels-1:0]       mem_gnt;
  logic [NumChannels-1:0][31:0] mem_addr;
  logic [NumChannels-1:0][31:0] mem_wdata;
  logic [NumChannels-1:0][ 3:0] mem_strb;
  logic [NumChannels-1:0]       mem_we;
  logic [NumChannels-1:0]       mem_rvalid;
  logic [NumChannels-1:0][31:0] mem_rdata;
  logic [NumChannels-1:0]       mem_err;

  ////////////////////////////////////////
  //  AXI4 Protocol Converter (PULP IP) //
  ////////////////////////////////////////
  axi_to_detailed_mem #(
      .axi_req_t   (axi_req_t),
      .axi_resp_t  (axi_rsp_t),
      .AddrWidth   (32),
      .DataWidth   (AxiDataWidth),
      .IdWidth     (AxiIdWidth),
      .UserWidth   (AxiUserWidth),
      .NumBanks    (NumChannels),
      .BufDepth    (BufDepth),
      .HideStrb    (1'b1),
      .OutFifoDepth(32'd1)
  ) i_axi_to_detailed_mem (
      .clk_i       (clk_i),
      .rst_ni      (rst_ni),
      .busy_o      (),
      .axi_req_i   (axi_req_i),
      .axi_resp_o  (axi_rsp_o),
      .mem_req_o   (mem_req),
      .mem_gnt_i   (mem_gnt),
      .mem_addr_o  (mem_addr),
      .mem_wdata_o (mem_wdata),
      .mem_strb_o  (mem_strb),
      .mem_atop_o  (),
      .mem_lock_o  (),
      .mem_we_o    (mem_we),
      .mem_id_o    (),
      .mem_user_o  (),
      .mem_cache_o (),
      .mem_prot_o  (),
      .mem_qos_o   (),
      .mem_region_o(),
      .mem_rvalid_i(mem_rvalid),
      .mem_rdata_i (mem_rdata),
      .mem_err_i   (mem_err),
      .mem_exokay_i('0)
  );

  /////////////////////////
  //      Mage Core      //
  /////////////////////////
  mage_wrapper #(
      .NumChannels           (NumChannels),
      .AllowExternalSpmInExec(AllowExternalSpmInExec)
  ) mage_wrapper_inst (
      .clk_i       (clk_i),
      .rst_n_i     (rst_ni),
      .ext_req_i   (mem_req),
      .ext_we_i    (mem_we),
      .ext_strb_i  (mem_strb),
      .ext_addr_i  (mem_addr),
      .ext_wdata_i (mem_wdata),
      .ext_gnt_o   (mem_gnt),
      .ext_rvalid_o(mem_rvalid),
      .ext_rdata_o (mem_rdata),
      .ext_err_o   (mem_err),
      .mage_intr_o (mage_intr_o)
  );

endmodule : mage_axi_wrapper
