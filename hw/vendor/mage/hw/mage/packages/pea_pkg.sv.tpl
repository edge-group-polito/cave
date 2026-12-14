// Copyright 2025 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: pea_pkg.sv
// Author: Alessio Naclerio
// Date: 26/02/2025
// Description: Package for CGRA's Processing Element Array

<%import math as m
log_n_neigh = 1 if n_neigh_pe == 1 else m.ceil(m.log2(n_neigh_pe))
if dae_cgra == 1:
  n_inputs_pe = n_neigh_pe + n_pe_in_mem + 3
else:
  n_inputs_pe = n_pe_in_stream + n_neigh_pe + 4
log_n_inputs_pe = 1 if n_inputs_pe == 1 else m.ceil(m.log2(n_inputs_pe))
%>

package pea_pkg;

  import agu_pkg::*;
  

  ////////////////////////////////////////////////////////////////
  //             Configuration Registers Parameters             //
  ////////////////////////////////////////////////////////////////
  localparam unsigned KMEM_SIZE = ${kernel_len};
  localparam unsigned N_CFG_ADDR_BITS = (KMEM_SIZE == 1) ? 1 : $clog2(KMEM_SIZE);
  localparam unsigned N_CFG_BITS_PE = 32;

  ////////////////////////////////////////////////////////////////
  //         Processing Element Array (PEA) Parameters          //
  ////////////////////////////////////////////////////////////////
  
  ////////////////////////////////
  //     Common Parameters      //
  ////////////////////////////////
  // Number of bits of operands 
  localparam unsigned N_BITS = 32;
  // PEA columns and rows
  localparam unsigned M = ${n_pea_cols};
  localparam unsigned N = ${n_pea_rows};
  localparam unsigned LOG_M = $clog2(M);
  localparam unsigned LOG_N = $clog2(N);
  // number of neighbouring PEs
  localparam unsigned N_NEIGH_PE = ${n_neigh_pe};
  // Number of supported instructions (fixed 5-bit opcode)
  localparam unsigned N_OPERATIONS = 32;
  localparam unsigned LOG_N_OPERATIONS = (N_OPERATIONS == 1) ? 1 : $clog2(N_OPERATIONS);

%if dae_cgra == 1:
  ////////////////////////////////
  //        DAE PE Groups       //
  ////////////////////////////////
  // PE groups
  localparam unsigned N_PE_GROUP = N_STREAMS;
  localparam unsigned N_PE_PER_GROUP = N_AGE_PER_STREAM;
  localparam unsigned LOG_N_PE_PER_GROUP = $clog2(N_PE_PER_GROUP);

  localparam unsigned N_IN_PEA = N_AGE_TOT;
  localparam unsigned N_OUT_PEA = N_AGE_TOT;
%endif

%if activation_computation == 1:
  ////////////////////////////////
  // Activation-related Params  //
  ////////////////////////////////
  localparam unsigned N_RADIX = 16;
  localparam unsigned N_DIV_STAGE = 8;
%endif

  ////////////////////////////////
  //   Number of PE's inputs    //
  ////////////////////////////////
  localparam unsigned N_INPUTS_PE = ${n_neigh_pe + n_pe_in_mem + 3};
  localparam unsigned LOG_N_INPUTS_PE = (N_INPUTS_PE == 1) ? 1 : $clog2(N_INPUTS_PE);
  
  ////////////////////////////////
  // PE Instruction Word Fields //
  ////////////////////////////////
  localparam unsigned OP_A_SEL_LSB       = 0;
  localparam unsigned OP_A_SEL_MSB       = LOG_N_INPUTS_PE - 1;
  localparam unsigned OP_B_SEL_LSB       = OP_A_SEL_MSB + 1;
  localparam unsigned OP_B_SEL_MSB       = OP_B_SEL_LSB + LOG_N_INPUTS_PE - 1;
  localparam unsigned INSTR_SEL_LSB      = OP_B_SEL_MSB + 1;
  localparam unsigned INSTR_SEL_MSB      = INSTR_SEL_LSB + LOG_N_OPERATIONS - 1;
  
  %if format_part == 1:
    localparam unsigned VEC_MODE_SEL_LSB   = INSTR_SEL_MSB + 1;
    localparam unsigned VEC_MODE_SEL_MSB   = VEC_MODE_SEL_LSB + 2 - 1;
  %endif
  
  %if has_delay_pe == 1:
    %if format_part == 1:
    localparam unsigned DELAY_PE_SEL_LSB    = VEC_MODE_SEL_MSB + 1;
    %else:
    localparam unsigned DELAY_PE_SEL_LSB    = INSTR_SEL_MSB + 1;
    %endif
    localparam unsigned DELAY_PE_SEL_MSB    = DELAY_PE_SEL_LSB + $clog2(N_NEIGH_PE) - 1;
    localparam unsigned DELAY_PE_OP_SEL_LSB = DELAY_PE_SEL_MSB + 1;
    localparam unsigned DELAY_PE_OP_SEL_MSB = DELAY_PE_OP_SEL_LSB + 3 - 1;
    localparam unsigned DELAY_FWD_SEL_LSB   = DELAY_PE_OP_SEL_MSB + 1;
    localparam unsigned DELAY_FWD_SEL_MSB   = DELAY_FWD_SEL_LSB + $clog2(N_NEIGH_PE) - 1;
    localparam unsigned DELAY_IN_PE_SEL_LSB = DELAY_FWD_SEL_MSB + 1;
    localparam unsigned DELAY_IN_PE_SEL_MSB = DELAY_IN_PE_SEL_LSB + LOG_N_INPUTS_PE - 1;
    localparam unsigned DELAY_DEPTH_LSB     = DELAY_IN_PE_SEL_MSB + 1;
    localparam unsigned DELAY_DEPTH_MSB     = DELAY_DEPTH_LSB + 2 - 1;
  %endif

%if dae_cgra == 1:
  ////////////////////////////////
  //Kernel Controller Parameters//
  ////////////////////////////////
  localparam unsigned NBIT_LP_P_K_E = 2;

  typedef struct packed {
    logic [NBIT_LP_P_K_E-1:0] len_e;
    logic [NBIT_LP_P_K_E-1:0] len_k;
    logic [NBIT_LP_P_K_E-1:0] len_p;
    logic [4-1:0] len_dfg;
  } loop_pipeline_info_t;
%endif

  ////////////////////////////////
  //   PE Instruction Opcodes   //
  ////////////////////////////////
%if activation_computation == 1:
  typedef enum logic[LOG_N_OPERATIONS-1:0]{
    NOP       = 5'b00000,
    ABS       = 5'b00001,
    ADD       = 5'b00010,
    SUB       = 5'b00011,
    MUL       = 5'b00100,
    LSH       = 5'b00101,
    ARSH      = 5'b00110,
    LRSH      = 5'b00111,
    MAX       = 5'b01000,
    MIN       = 5'b01001,
    DIV       = 5'b01010,
    REM       = 5'b01011,
    ACC       = 5'b01100,
    MAXS      = 5'b01101,
    SHACC     = 5'b01110,
    SGNSEL    = 5'b01111,
    ABSDIV    = 5'b10000,
    ABSMIN    = 5'b10001,
    ABSREM    = 5'b10010,
    ADDPOW    = 5'b10011,
    SUBPOW    = 5'b10100,
    SGNCSUB   = 5'b10101,
    CADDMUL   = 5'b10110,
    ADDCMUL   = 5'b10111,
    CMULADD   = 5'b11000,
    CADDDIV   = 5'b11001,
    MULCARSH  = 5'b11010,
    CLSHSUB   = 5'b11011,
    BPSEL     = 5'b11100,
    CMULADD_PW  = 5'b11101,
    CLIP      = 5'b11110
  } fu_instr_t;
%elif gemm_computation == 1:
  typedef enum logic[LOG_N_OPERATIONS-1:0]{
    NOP       = 5'b00000,
    MUL       = 5'b00001,
    SUB       = 5'b00010,
    LSH       = 5'b00011,
    LRSH      = 5'b00100,
    ARSH      = 5'b00101,
    MAX       = 5'b00110,
    MIN       = 5'b00111,
    ABS       = 5'b01000,
    ACC       = 5'b01001,
    ADD       = 5'b01010,
    FW_A      = 5'b01011,
    FW_B      = 5'b01100,
    MULH      = 5'b01101
  } fu_instr_t;
%endif

  ////////////////////////////////
  //     PE Interconnection     //
  ////////////////////////////////

  typedef enum logic [LOG_N_INPUTS_PE-1:0]{
<% idx = 0 %>
    CONSTANT   = ${log_n_inputs_pe}'d${idx}, <% idx += 1 %>
  %for i in range(n_pe_in_mem):
    MEM_IN_${i} = ${log_n_inputs_pe}'d${idx}, <% idx += 1 %>
  %endfor
  %for neigh in pattern_neigh_pe:
    ${neigh} = ${log_n_inputs_pe}'d${idx}, <% idx += 1 %>
  %endfor
    SELF       = ${log_n_inputs_pe}'d${idx}, <% idx += 1 %>
    DELAY_OP   = ${log_n_inputs_pe}'d${idx}
  }pe_mux_sel_t;

%if has_delay_pe:
  typedef enum logic [$clog2(N_NEIGH_PE)-1:0] {
  %for i, neigh in enumerate(pattern_neigh_pe):
    D_${neigh} = ${log_n_neigh}'d${i}${',' if i < len(pattern_neigh_pe)-1 else ''}
  %endfor
  } delay_pe_mux_sel_t;

  typedef enum logic [2:0] {
    D_PE_OP_NONE = 3'b000,
    D_PE_RES     = 3'b001,
    D_PE_OP_A    = 3'b010,
    D_PE_OP_B    = 3'b011,
    D_DELAY_OP   = 3'b100,
    D_PE_INPUT   = 3'b101
  } delay_pe_op_mux_sel_t;
%endif

%if dae_cgra == 1:
  ////////////////////////////////////////////////////////////////
  //                         FSM States                         //
  ////////////////////////////////////////////////////////////////
  typedef enum logic [1:0] {
    IDLE,
    EXEC,
    DONE
  } state_t;
%endif
endpackage : pea_pkg
