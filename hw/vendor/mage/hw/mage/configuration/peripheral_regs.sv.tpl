// Copyright 2025 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: peripheral_registers.sv
// Author: Alessio Naclerio
// Date: 26/02/2025
// Description: This module contains the configuration registers for the CGRA
<%import math as m%>
module peripheral_regs
  import agu_pkg::*;
  import xbar_pkg::*;
  import pea_pkg::*;
  import reg_pkg::*;
  import mage_reg_pkg::*;
(
    input logic clk_i,
    input logic rst_n_i,
    input reg_req_t reg_req_i,
    output reg_rsp_t reg_rsp_o,
    ////////////////////////////////
    //     DAE Configuration      //
    ////////////////////////////////
    input state_t state_i,
    ////////////////////////////////
    //   General Configuration    //
    ////////////////////////////////
    // Start
    output logic reg_start_o,
    // Iteration Interval
    output logic [NBIT_II-1:0] reg_II_o,
  %if kernel_len != 1:
    output logic [N-1:0][M-1:0] reg_static_n_timemux_cgra_pea_o,
    output logic reg_static_n_timemux_mage_o,
    output logic reg_static_n_timemux_cgra_pea_out_regs_o,
    output logic reg_static_n_timemux_cgra_xbar_o,
  %endif
  %if format_part == 1:
    // vector mode for packet SIMD
    output logic [1:0] reg_acc_vec_mode_o,
  %endif
    ////////////////////////////////
    //     AGU Configuration      //
    ////////////////////////////////
  %if kernel_len != 1:
    output loop_pipeline_info_t reg_lp_info_o,
  %endif
    output loop_vars_t [N_LP-1:0] reg_loop_vars_o,
    output logic [N_AGE_TOT-1:0][N_IVS-1:0][NBIT_LP_IV-1:0] reg_age_strides_o,
    output logic [N_AGE_TOT-1:0][LOG2_HWLP_RF_SIZE-1:0] reg_age_acc_hwlp_sel_o,
    output logic [ACC_CFGMEM_SIZE-1:0][N_AGE_TOT-1:0][NBIT_CFG_STREAM_WORD-1:0] reg_agu_cfgmem_o,
    ////////////////////////////////
    //    XBars Configuration     //
    ////////////////////////////////
    output logic [N_OUT_PEA-1:0][KMEM_SIZE-1:0][${int(max(m.ceil(m.log2(n_pea_cols)), 2))}-1:0] reg_cfg_sel_out_pea_o,
    output logic [N_AGE_TOT-1:0][KMEM_SIZE-1:0][${int(max(m.ceil(m.log2(n_age_per_stream)), 2))}-1:0] reg_cfg_load_age_sel_o,
    output logic [N_BANKS-1:0][KMEM_SIZE-1:0][${int(max(m.ceil(m.log2(n_age_per_stream)), 2))}-1:0] reg_cfg_pea_dmem_sel_o,
    output logic [2:0] reg_block_size_o,
    output logic [N_STREAMS-1:0] reg_stream_xor_mode_o,
    ////////////////////////////////
    //     PEA Configuration      //
    ////////////////////////////////
    output logic [N-1:0][M-1:0][31:0] reg_pea_constants_o,
    output logic [N-1:0][M-1:0][KMEM_SIZE-1:0][32-1:0] reg_cfg_pea_o
);
  mage_hw2reg_t hw2reg;
  mage_reg2hw_t reg2hw;

  mage_reg_top #(
      .reg_req_t(reg_req_t),
      .reg_rsp_t(reg_rsp_t)
  ) mage_reg_top_i (
      .clk_i(clk_i),
      .rst_ni(rst_n_i),
      .reg_req_i(reg_req_i),
      .reg_rsp_o(reg_rsp_o),
      .reg2hw(reg2hw),
      .hw2reg(hw2reg),
      .devmode_i(1'b1)
  );

<%load_age_sel_count = int(m.ceil(((n_age_tot*m.log2(max(n_age_per_stream,4)))*kernel_len)/32))%>
<%pea_dmem_sel_count = int(m.ceil(((n_age_tot*m.log2(max(n_age_per_stream,4)))*kernel_len)/32))%>
<%out_pea_sel_count = int(m.ceil(((2*n_pea_rows*m.log2(max(n_pea_cols, 4)))*kernel_len)/32))%>
  logic [${load_age_sel_count*32-1}:0] flat_load_age_sel;
  logic [${pea_dmem_sel_count*32-1}:0] flat_pea_dmem_sel;
  logic [${out_pea_sel_count*32-1}:0] flat_out_pea_sel;

  always_comb begin
    ////////////////////////////////
    //     DAE Configuration      //
    ////////////////////////////////

    ////////////////////////////////
    //           Status           //
    ////////////////////////////////
    hw2reg.status.done.de = (state_i == DONE || state_i == EXEC) ? 1'b1 : 1'b0;
    hw2reg.status.done.d = (state_i == DONE) ? 1'b1 : 1'b0;
    hw2reg.status.start.de = (state_i == DONE) ? 1'b1 : 1'b0;
    hw2reg.status.start.d = 1'b0;
    reg_start_o = reg2hw.status.start.q;
    reg_block_size_o = {reg2hw.block_size.cpu_xor_mode.q, reg2hw.block_size.bs.q};
    reg_stream_xor_mode_o = reg2hw.stream_xor_mode.q;

    ////////////////////////////////
    //   General Configuration    //
    ////////////////////////////////
    reg_II_o = reg2hw.gen_cfg.ii.q;
%if format_part == 1:
    reg_acc_vec_mode_o = reg2hw.gen_cfg.acc_vec_mode.q[1:0];
%endif
%if kernel_len != 1:
    for(int i = 0; i < N; i++) begin
        for(int j = 0; j < M; j++) begin
            reg_static_n_timemux_cgra_pea_o[i][j] = reg2hw.pea_control_snt.q[i * M + j];
        end
    end
    //reg_static_n_timemux_cgra_pea_o = reg2hw.gen_cfg.s_n_t_mage_pea.q;
    reg_static_n_timemux_cgra_pea_out_regs_o = reg2hw.gen_cfg.s_n_t_mage_pea_out_regs.q;
    reg_static_n_timemux_cgra_xbar_o = reg2hw.gen_cfg.s_n_t_mage_xbar.q;
    reg_static_n_timemux_mage_o = reg2hw.gen_cfg.s_n_t_mage.q;
%endif

    ////////////////////////////////
    //        AGE Strides         //
    ////////////////////////////////
%for s in range(n_age_tot):
  %for i in range(4):
    reg_age_strides_o[${s}][${i}] = reg2hw.strides[${s}].s${i}.q;
  %endfor
%endfor

    ////////////////////////////////
    //    Acc HWLP RF Selectors   //
    ////////////////////////////////
  %for i in range(n_age_tot):
    reg_age_acc_hwlp_sel_o[${i}] = reg2hw.acc_hwlp_sel_${int(i/8)}.s${int(i%8)}.q;
  %endfor

    ////////////////////////////////
    //            HWLP            //
    ////////////////////////////////
    reg_loop_vars_o[0].iv = reg2hw.ilb_hwl.ilb_0.q;
    reg_loop_vars_o[1].iv = reg2hw.ilb_hwl.ilb_1.q;
    reg_loop_vars_o[2].iv = reg2hw.ilb_hwl.ilb_2.q;
    reg_loop_vars_o[3].iv = reg2hw.ilb_hwl.ilb_3.q;
    reg_loop_vars_o[0].fv = reg2hw.flb_hwl.flb_0.q;
    reg_loop_vars_o[1].fv = reg2hw.flb_hwl.flb_1.q;
    reg_loop_vars_o[2].fv = reg2hw.flb_hwl.flb_2.q;
    reg_loop_vars_o[3].fv = reg2hw.flb_hwl.flb_3.q;
    reg_loop_vars_o[0].inc = reg2hw.inc_hwl.inc_0.q;
    reg_loop_vars_o[1].inc = reg2hw.inc_hwl.inc_1.q;
    reg_loop_vars_o[2].inc = reg2hw.inc_hwl.inc_2.q;
    reg_loop_vars_o[3].inc = reg2hw.inc_hwl.inc_3.q;

    ////////////////////////////////
    //            AGU             //
    ////////////////////////////////
    for(int i = 0; i < ACC_CFGMEM_SIZE; i++) begin
%for i in range(n_age_tot):
      reg_agu_cfgmem_o[i][${i}] = reg2hw.cfg_mage_age_${i}[i].q[NBIT_CFG_STREAM_WORD-1:0];
%endfor

    end
%if kernel_len != 1:
    ////////////////////////////////
    //            PKE             //
    ////////////////////////////////
    reg_lp_info_o.len_e = reg2hw.pke.len_e.q[N_CFG_ADDR_BITS-1:0];
    reg_lp_info_o.len_k = reg2hw.pke.len_k.q[N_CFG_ADDR_BITS-1:0];
    reg_lp_info_o.len_p = reg2hw.pke.len_p.q[N_CFG_ADDR_BITS-1:0];
    reg_lp_info_o.len_dfg = reg2hw.pke.len_dfg.q;
%endif

    ////////////////////////////////
    //           XBars            //
    ////////////////////////////////
%for r in range(load_age_sel_count):
    flat_load_age_sel[${(r+1)*32-1}:${r*32}] = reg2hw.load_age_sel[${r}].q;
%endfor
<%prev_idx = 0%>
<%sel_bits = int(max(m.ceil(m.log2(n_age_per_stream)), 2))%>
<%idx = sel_bits%>
%for s in range(n_age_tot):
    %for k in range(kernel_len):
    reg_cfg_load_age_sel_o[${s}][${k}] = flat_load_age_sel[${idx-1}:${prev_idx}]; <%prev_idx = idx%> <%idx = idx + sel_bits%>
    %endfor
%endfor

%for r in range(pea_dmem_sel_count):
    flat_pea_dmem_sel[${(r+1)*32-1}:${r*32}] = reg2hw.pea_dmem_sel[${r}].q;
%endfor
<%prev_idx = 0%>
<%idx = sel_bits%>
%for s in range(n_age_tot):
    %for k in range(kernel_len):
    reg_cfg_pea_dmem_sel_o[${s}][${k}] = flat_pea_dmem_sel[${idx-1}:${prev_idx}]; <%prev_idx = idx%> <%idx = idx + sel_bits%>
    %endfor
%endfor

%for r in range(out_pea_sel_count):
    flat_out_pea_sel[${(r+1)*32-1}:${r*32}] = reg2hw.out_pea_sel[${r}].q;
%endfor
<%prev_idx = 0%>
<%out_sel_bits = int(max(m.ceil(m.log2(n_pea_cols)), 2))%>
<%idx = out_sel_bits%>
%for r in range(min(n_age_tot, 16)):
    %for k in range(kernel_len):
    reg_cfg_sel_out_pea_o[${r}][${k}] = flat_out_pea_sel[${idx-1}:${prev_idx}]; <%prev_idx = idx%> <%idx = idx + out_sel_bits%>
    %endfor
%endfor
%for r in range(min(n_age_tot, 16), n_age_tot):
    %for k in range(kernel_len):
    reg_cfg_sel_out_pea_o[${r}][${k}] = '0;
    %endfor
%endfor

    ////////////////////////////////
    //            PEA             //
    ////////////////////////////////
%for r in range(n_pea_rows):
  %for c in range(n_pea_cols):
    reg_pea_constants_o[${r}][${c}] = reg2hw.pea_constants[${r*n_pea_cols+c}].q; 
  %endfor
%endfor
    for (int i = 0; i < KMEM_SIZE; i++) begin
%for r in range(n_pea_rows):
  %for c in range(n_pea_cols):
      reg_cfg_pea_o[${r}][${c}][i] = reg2hw.cfg_pe_${r}${c}[i].q; 
  %endfor
%endfor
    end
  end

endmodule : peripheral_regs
