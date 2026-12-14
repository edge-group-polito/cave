// Copyright 2026 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: mage_axi_arbiter.sv
// Description: Multi-channel address-routing and conflict-arbitration unit for Mage.
//              Instantiates NumChannels = AxiDataWidth/32 combinational address decoders
//              (mage_addr_map_ch), grants conflict-free channels in parallel (1 beat/cycle),
//              applies per-channel backpressure on bank/CSR conflicts, and aligns all read
//              responses (1-cycle SRAM + 1-cycle registered CSR) to mem_rvalid_o.

module mage_axi_arbiter
  import pea_pkg::*;
  import agu_pkg::*;
  import reg_pkg::*;
#(
    parameter int unsigned NumChannels            = 2,
    parameter bit          AllowExternalSpmInExec = 1'b0
) (
    input  logic                                              clk_i,
    input  logic                                              rst_n_i,
    input  state_t                                            state_i,
    input  logic     [            2:0]                        reg_block_size_i,
    input  logic     [  N_STREAMS-1:0]                        reg_stream_xor_mode_i,
    /* AGU to internal SpM */
    input  logic     [    N_BANKS-1:0]                        agu_dmem_req_i,
    input  logic     [    N_BANKS-1:0]                        agu_dmem_we_i,
    input  logic     [    N_BANKS-1:0][$clog2(BANK_SIZE)-1:0] agu_dmem_addr_i,
    input  logic     [    N_BANKS-1:0][           N_BITS-1:0] agu_dmem_wdata_i,
    output logic     [    N_BANKS-1:0][           N_BITS-1:0] agu_dmem_rdata_o,
    /* Internal SpM physical banks */
    output logic     [    N_BANKS-1:0]                        dmem_req_o,
    output logic     [    N_BANKS-1:0]                        dmem_we_o,
    output logic     [    N_BANKS-1:0][                  3:0] dmem_be_o,
    output logic     [    N_BANKS-1:0][$clog2(BANK_SIZE)-1:0] dmem_addr_o,
    output logic     [    N_BANKS-1:0][           N_BITS-1:0] dmem_wdata_o,
    input  logic     [    N_BANKS-1:0][           N_BITS-1:0] dmem_rdata_i,
    /* Internal CSR reg_intf */
    output reg_req_t                                          reg_req_o,
    input  reg_rsp_t                                          reg_rsp_i,
    /* Parallel 32-bit external memory-stream channels from axi_to_detailed_mem */
    input  logic     [NumChannels-1:0]                        ext_req_i,
    input  logic     [NumChannels-1:0]                        ext_we_i,
    input  logic     [NumChannels-1:0][                  3:0] ext_strb_i,
    input  logic     [NumChannels-1:0][                 31:0] ext_addr_i,
    input  logic     [NumChannels-1:0][                 31:0] ext_wdata_i,
    output logic     [NumChannels-1:0]                        ext_gnt_o,
    output logic     [NumChannels-1:0]                        ext_rvalid_o,
    output logic     [NumChannels-1:0][                 31:0] ext_rdata_o,
    output logic     [NumChannels-1:0]                        ext_err_o
);

  localparam int unsigned BankIdWidth = ($clog2(N_BANKS) > 0) ? $clog2(N_BANKS) : 1;
  localparam int unsigned PrioWidth = (NumChannels > 1) ? $clog2(NumChannels) : 1;

  // Per-channel combinational decode signals
  logic [NumChannels-1:0]                        ch_is_spm;
  logic [NumChannels-1:0]                        ch_is_csr;
  logic [NumChannels-1:0]                        ch_addr_err;
  logic [NumChannels-1:0][      BankIdWidth-1:0] ch_bank_id;
  logic [NumChannels-1:0][          N_BANKS-1:0] ch_bank_mask;
  logic [NumChannels-1:0][$clog2(BANK_SIZE)-1:0] ch_word_addr;
  logic [NumChannels-1:0][                  8:0] ch_csr_addr;

  for (genvar ch = 0; ch < NumChannels; ch++) begin : gen_addr_map_ch
    mage_addr_map_ch i_addr_map_ch (
        .addr_i               (ext_addr_i[ch]),
        .reg_block_size_i     (reg_block_size_i),
        .reg_stream_xor_mode_i(reg_stream_xor_mode_i),
        .is_spm_o             (ch_is_spm[ch]),
        .is_csr_o             (ch_is_csr[ch]),
        .addr_err_o           (ch_addr_err[ch]),
        .bank_id_o            (ch_bank_id[ch]),
        .bank_mask_o          (ch_bank_mask[ch]),
        .bank_word_addr_o     (ch_word_addr[ch]),
        .csr_addr_o           (ch_csr_addr[ch])
    );
  end

  // Round-robin base pointer to prevent channel starvation under bank/CSR conflicts
  logic [PrioWidth-1:0]                        rr_q;

  // Combinational arbitration outputs toward SpM and CSR
  logic [  N_BANKS-1:0]                        ext_bank_req;
  logic [  N_BANKS-1:0]                        ext_bank_we;
  logic [  N_BANKS-1:0][                  3:0] ext_bank_be;
  logic [  N_BANKS-1:0][$clog2(BANK_SIZE)-1:0] ext_bank_addr;
  logic [  N_BANKS-1:0][           N_BITS-1:0] ext_bank_wdata;

  always_comb begin
    logic        [    N_BANKS-1:0] bank_claimed;
    logic                          csr_claimed;
    logic                          spm_allowed;
    logic        [BankIdWidth-1:0] bid;
    int unsigned                   ch;

    bank_claimed   = '0;
    csr_claimed    = 1'b0;
    spm_allowed    = AllowExternalSpmInExec || (state_i != EXEC);
    bid            = '0;

    ext_gnt_o      = '0;
    ext_bank_req   = '0;
    ext_bank_we    = '0;
    ext_bank_be    = '0;
    ext_bank_addr  = '0;
    ext_bank_wdata = '0;
    reg_req_o      = '0;

    for (int idx = 0; idx < NumChannels; idx++) begin
      ch = (int'(rr_q) + idx) % NumChannels;

      if (ext_req_i[ch]) begin
        if (ch_addr_err[ch]) begin
          // Invalid address: accept immediately and signal error on response cycle
          ext_gnt_o[ch] = 1'b1;
        end else if (ch_is_csr[ch]) begin
          // CSR port is single-port 32-bit (mage_reg_top always has ready = 1'b1)
          if (!csr_claimed) begin
            csr_claimed     = 1'b1;
            ext_gnt_o[ch]   = 1'b1;
            reg_req_o.valid = 1'b1;
            reg_req_o.write = ext_we_i[ch];
            reg_req_o.wstrb = ext_strb_i[ch];
            reg_req_o.addr  = {23'd0, ch_csr_addr[ch]};
            reg_req_o.wdata = ext_wdata_i[ch];
          end
        end else if (ch_is_spm[ch] && spm_allowed) begin
          bid = ch_bank_id[ch];
          if (!bank_claimed[bid]) begin
            bank_claimed[bid]   = 1'b1;
            ext_gnt_o[ch]       = 1'b1;
            ext_bank_req[bid]   = 1'b1;
            ext_bank_we[bid]    = ext_we_i[ch];
            ext_bank_be[bid]    = ext_strb_i[ch];
            ext_bank_addr[bid]  = ch_word_addr[ch];
            ext_bank_wdata[bid] = ext_wdata_i[ch];
          end
        end
      end
    end
  end

  // Rotate round-robin priority only when a conflict actually stalls a pending channel
  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      rr_q <= '0;
    end else if (NumChannels > 1) begin
      if ((|(ext_req_i & ~ext_gnt_o)) && (|(ext_req_i & ext_gnt_o))) begin
        rr_q <= (int'(rr_q) == (NumChannels - 1)) ? '0 : (rr_q + PrioWidth'(1));
      end
    end
  end

  // Physical SpM bank muxing (EXEC vs IDLE/DONE)
  always_comb begin
    if (state_i == EXEC) begin
      if (AllowExternalSpmInExec) begin
        dmem_req_o = agu_dmem_req_i | ext_bank_req;
        for (int i = 0; i < N_BANKS; i++) begin
          dmem_we_o[i]    = ext_bank_req[i] ? ext_bank_we[i]    : agu_dmem_we_i[i];
          dmem_be_o[i]    = ext_bank_req[i] ? ext_bank_be[i]    : 4'b1111;
          dmem_addr_o[i]  = ext_bank_req[i] ? ext_bank_addr[i]  : agu_dmem_addr_i[i];
          dmem_wdata_o[i] = ext_bank_req[i] ? ext_bank_wdata[i] : agu_dmem_wdata_i[i];
        end
      end else begin
        dmem_req_o   = agu_dmem_req_i;
        dmem_we_o    = agu_dmem_we_i;
        dmem_be_o    = {N_BANKS{4'b1111}};
        dmem_addr_o  = agu_dmem_addr_i;
        dmem_wdata_o = agu_dmem_wdata_i;
      end
      agu_dmem_rdata_o = dmem_rdata_i;
    end else begin
      dmem_req_o       = ext_bank_req;
      dmem_we_o        = ext_bank_we;
      dmem_be_o        = ext_bank_be;
      dmem_addr_o      = ext_bank_addr;
      dmem_wdata_o     = ext_bank_wdata;
      agu_dmem_rdata_o = '0;
    end
  end

  // 1-cycle response alignment for both SpM (1-cycle SRAM) and CSR (registered 0-cycle reg_top)
  logic [NumChannels-1:0]                  resp_valid_q;
  logic [NumChannels-1:0]                  resp_is_csr_q;
  logic [NumChannels-1:0]                  resp_err_q;
  logic [NumChannels-1:0][BankIdWidth-1:0] resp_bank_id_q;
  logic [           31:0]                  resp_csr_rdata_q;

  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      resp_valid_q     <= '0;
      resp_is_csr_q    <= '0;
      resp_err_q       <= '0;
      resp_bank_id_q   <= '0;
      resp_csr_rdata_q <= '0;
    end else begin
      for (int ch = 0; ch < NumChannels; ch++) begin
        logic hs;
        hs = ext_req_i[ch] & ext_gnt_o[ch];
        resp_valid_q[ch]   <= hs;
        resp_is_csr_q[ch]  <= ch_is_csr[ch];
        resp_bank_id_q[ch] <= ch_bank_id[ch];
        resp_err_q[ch]     <= ch_addr_err[ch] ? 1'b1 : (ch_is_csr[ch] ? reg_rsp_i.error : 1'b0);
        if (hs && ch_is_csr[ch]) begin
          resp_csr_rdata_q <= reg_rsp_i.rdata;
        end
      end
    end
  end

  for (genvar ch = 0; ch < NumChannels; ch++) begin : gen_resp_out
    assign ext_rvalid_o[ch] = resp_valid_q[ch];
    assign ext_err_o[ch] = resp_err_q[ch];
    assign ext_rdata_o[ch]  = resp_is_csr_q[ch] ? resp_csr_rdata_q : dmem_rdata_i[resp_bank_id_q[ch]];
  end

endmodule : mage_axi_arbiter
