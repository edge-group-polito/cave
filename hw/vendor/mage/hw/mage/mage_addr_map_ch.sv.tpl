// Copyright 2026 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: mage_addr_map_ch.sv
// Description: Combinational per-channel address decoder for unified AXI4 Mage access.
//              Translates a 32-bit external byte address into SpM (bank_id, word_offset)
//              or CSR (9-bit byte offset), independent of the SoC AXI data bus width.

module mage_addr_map_ch
  import pea_pkg::*;
  import agu_pkg::*;
(
    input  logic [          31:0]                        addr_i,
    input  logic [           2:0]                        reg_block_size_i,
    input  logic [ N_STREAMS-1:0]                        reg_stream_xor_mode_i,
    output logic                                         is_spm_o,
    output logic                                         is_csr_o,
    output logic                                         addr_err_o,
    output logic [($clog2(N_BANKS) > 0 ? $clog2(N_BANKS) : 1)-1:0] bank_id_o,
    output logic [   N_BANKS-1:0]                        bank_mask_o,
    output logic [$clog2(BANK_SIZE)-1:0]                 bank_word_addr_o,
    output logic [           8:0]                        csr_addr_o
);

<%
import math as m
word_bits = int(m.log2(num_words))
bank_bits = max(int(m.ceil(m.log2(n_age_tot))), 1)
bank_lsb = word_bits
bank_msb = bank_lsb + bank_bits - 1
addr_lrs_width = max(bank_msb + 1, 17)
bank_id_width = max(int(m.ceil(m.log2(n_age_tot))), 1)
%>
  logic                                 in_spm_region;
  logic                                 in_csr_region;
  logic [          ${addr_lrs_width-1}:0] addr_lrs_2;
  logic [                 N_BANKS-1:0]  active_banks;
  logic [          ${bank_bits-1}:0]    bank_idx_raw;
  logic [     $clog2(BANK_SIZE)-1:0]    addr_to_bank;
  logic [       ${bank_id_width-1}:0]   decoded_bank_id;

  // Unified 2 MB Mage address space at 0xF000_0000:
  //   - SpM: 0xF000_0000 .. 0xF00F_FFFF (addr[31:20] == 12'hF00)
  //   - CSR: 0xF010_0000 .. 0xF010_0FFF (addr[31:12] == 20'hF0100)
  assign in_spm_region = (addr_i[31:20] == 12'hF00);
  assign in_csr_region = (addr_i[31:12] == 20'hF0100);

  assign addr_lrs_2   = addr_i[${addr_lrs_width+1}:2];
  assign bank_idx_raw = addr_lrs_2[${bank_msb}:${bank_lsb}];

%for s, b_cnt in enumerate(n_age_per_stream_ds):
  <%
    b_s = 0 if b_cnt == 1 else int(m.log2(b_cnt))
    k_s = sum(n_age_per_stream_ds[:s])
  %>
  %if b_cnt == 1:
  logic stream_${s}_sel;
  assign stream_${s}_sel = (bank_idx_raw == ${bank_bits}'d${k_s});
  %else:
  logic stream_${s}_sel;
  logic [${b_s - 1}:0] stream_${s}_rel_bank;
  logic [${b_s + word_bits - 1}:0] stream_${s}_waddr;
  logic [${word_bits - 1}:0] stream_${s}_ba_interleaved;
  logic [${b_s - 1}:0] stream_${s}_bi_interleaved;
  logic [${b_s - 1}:0] stream_${s}_bi_xor;
  logic [${b_s - 1}:0] stream_${s}_bi_sel;
  logic [${word_bits - 1}:0] stream_${s}_ba_sel;
  logic stream_${s}_sn;

%if k_s == 0:
  assign stream_${s}_sel            = (bank_idx_raw <= ${bank_bits}'d${k_s + b_cnt - 1});
%else:
  assign stream_${s}_sel            = (bank_idx_raw >= ${bank_bits}'d${k_s} && bank_idx_raw <= ${bank_bits}'d${k_s + b_cnt - 1});
%endif
  assign stream_${s}_rel_bank       = ${b_s}'(bank_idx_raw - ${bank_bits}'d${k_s});
  assign stream_${s}_waddr          = {stream_${s}_rel_bank, addr_lrs_2[${word_bits - 1}:0]};
  assign stream_${s}_ba_interleaved = stream_${s}_waddr[${b_s + word_bits - 1}:${b_s}];
  assign stream_${s}_bi_interleaved = stream_${s}_waddr[${b_s - 1}:0];
  assign stream_${s}_sn             = ^stream_${s}_ba_interleaved;
  assign stream_${s}_bi_xor         = stream_${s}_bi_interleaved ^ (${b_s}'(stream_${s}_sn) << ${b_s - 1});

  assign stream_${s}_bi_sel = (reg_block_size_i[2] && reg_stream_xor_mode_i[${s}]) ? stream_${s}_bi_xor : stream_${s}_bi_interleaved;
  assign stream_${s}_ba_sel = stream_${s}_ba_interleaved;
  %endif
%endfor

  always_comb begin
    active_banks    = '0;
    addr_to_bank    = '0;
    decoded_bank_id = '0;

    if (reg_block_size_i[1:0] == 2'b00) begin
      addr_to_bank = addr_lrs_2[$clog2(BANK_SIZE)-1:0];
%for i in range(n_age_tot):
      if (bank_idx_raw == ${bank_bits}'d${i}) begin
        active_banks[${i}] = 1'b1;
        decoded_bank_id    = ${bank_id_width}'d${i};
      end
%endfor
    end else begin
%for s, b_cnt in enumerate(n_age_per_stream_ds):
  <%
    b_s = 0 if b_cnt == 1 else int(m.log2(b_cnt))
    k_s = sum(n_age_per_stream_ds[:s])
  %>
  %if b_cnt == 1:
      if (stream_${s}_sel) begin
        addr_to_bank       = addr_lrs_2[$clog2(BANK_SIZE)-1:0];
        active_banks[${k_s}] = 1'b1;
        decoded_bank_id    = ${bank_id_width}'d${k_s};
      end
  %else:
      if (stream_${s}_sel) begin
        addr_to_bank = stream_${s}_ba_sel;
    %for j in range(b_cnt):
      <% b_idx = k_s + j %>
        if (stream_${s}_bi_sel == ${b_s}'d${j}) begin
          active_banks[${b_idx}] = 1'b1;
          decoded_bank_id        = ${bank_id_width}'d${b_idx};
        end
    %endfor
      end
  %endif
%endfor
    end
  end

  assign is_spm_o         = in_spm_region & (|active_banks);
  assign is_csr_o         = in_csr_region;
  assign addr_err_o       = !(is_spm_o || is_csr_o);
  assign bank_id_o        = decoded_bank_id;
  assign bank_mask_o      = in_spm_region ? active_banks : '0;
  assign bank_word_addr_o = addr_to_bank;
  assign csr_addr_o       = addr_i[8:0];

endmodule : mage_addr_map_ch
