// Copyright 2025 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: pea.sv
// Author: Alessio Naclerio
// Date: 26/02/2025
// Description: Processing Element Array
<%import math as m%>
module pea
  import pea_pkg::*;
(
    input  logic                                                    clk_i,
    input  logic                                                    rst_n_i,
    ////////////////////////////////
    //   DAE Interface for PEA    //
    ////////////////////////////////
    input logic                                                     start_d_i,
    // Accumulation end signal from AGU
    input  logic [N_IN_PEA/2-1:0]                                   acc_match_i,
    // input data valid
    input logic [N_IN_PEA-1:0]                                      in_data_valid_i,
    // Input data from internal SpM
    input  logic   [N_IN_PEA-1:0][N_BITS-1:0]                       pea_data_i,
    // Selection of PEA outputs for each row
    input  logic   [N_OUT_PEA-1:0][ ${int(max(m.ceil(m.log2(n_pea_cols)), 2))}-1:0] sel_output_i,
    // PEA output data
    output logic   [N_OUT_PEA-1:0][N_BITS-1:0]                      pea_data_o,
    // Instruction word
    input  logic   [        N-1:0][     M-1:0][N_CFG_BITS_PE-1:0]   ctrl_pea_i,
    // Constant from configuration registers
    input  logic   [        N-1:0][     M-1:0][             31:0]   reg_constant_op_i
);


  ////////////////////////////////
  //     I/O Values of PEs      //
  ////////////////////////////////
  %for r in range(n_pea_rows):
      %for c in range(n_pea_cols):
  logic [     N_BITS-1:0]             out_data_pe${r}${c};  
      %endfor
  %endfor
  
  %for r in range(n_pea_rows):
      %for c in range(n_pea_cols):
  logic [N_INPUTS_PE-1:0][N_BITS-1:0] in_data_pe${r}${c};  
      %endfor
  %endfor

  ////////////////////////////////
  //    DAE: I/O of PEA Rows    //
  ////////////////////////////////
  logic   [ N_IN_PEA-1:0][N_BITS-1:0] in_data_pea;
  %for r in range(n_pea_rows):
  logic [          M-1:0][N_BITS-1:0] out_data_row${r};  
  %endfor

%if has_delay_pe == 1:
  ////////////////////////////////
  //       Delay Signals        //
  ////////////////////////////////
%for r in range(n_pea_rows):
    %for c in range(n_pea_cols):
  logic [N_NEIGH_PE-1:0][N_BITS-1:0] in_delay_op${r}${c};
    %endfor
%endfor

%for r in range(n_pea_rows):
    %for c in range(n_pea_cols):
  logic [N_BITS-1:0] out_delay_op${r}${c};
    %endfor
%endfor
%endif

  ////////////////////////////////
  // Streaming: Input Registers //
  ////////////////////////////////
  always_ff @(posedge clk_i, negedge rst_n_i) begin
    if (!rst_n_i) begin
      in_data_pea <= '0;
    end else begin
      for (int i = 0; i < N_IN_PEA; i++) begin
        if (start_d_i && in_data_valid_i[i]) begin
            in_data_pea[i] <= pea_data_i[i];
        end
      end
    end
  end

  ////////////////////////////////
  //  DAE: Output Construction  //
  ////////////////////////////////
  %for r in range(n_pea_rows):
      %for c in range(n_pea_cols):
  assign out_data_row${r}[${c}] = out_data_pe${r}${c}; 
      %endfor
  %endfor


%for s in range(n_age_tot):
    assign pea_data_o[${(s)}] = out_data_row${(s)%n_pea_rows}[sel_output_i[${(s)}]]; 
%endfor


<%
neigh_offsets = {
    "NW": (-1, -1),
    "UP": (-1,  0),
    "NE": (-1, +1),
    "LEFT": (0, -1),
    "RIGHT": (0, +1),
    "SW": (+1, -1),
    "DOWN": (+1,  0),
    "SE": (+1, +1),
}
%>
  ////////////////////////////////
  //  DAE: PE I/Os assignments  //
  ////////////////////////////////
  %for r in range(n_pea_rows):
    %for c in range(n_pea_cols):
  assign in_data_pe${r}${c}[CONSTANT] = reg_constant_op_i[${r}][${c}];
        %for i in range(len(pea_in_mem_placement[r])):
          %if pea_in_mem_placement[r][i] == "None":
  assign in_data_pe${r}${c}[MEM_IN_${i}] = '0;
          %else:
  assign in_data_pe${r}${c}[MEM_IN_${i}] = in_data_pea[${pea_in_mem_placement[r][i]}];      
          %endif
        %endfor    
      %for neigh in pattern_neigh_pe:
        <% dr, dc = neigh_offsets[neigh] %>
        %if (r + dr) < 0 or (c + dc) < 0 or (r + dr) >= n_pea_rows or (c + dc) >= n_pea_cols:
  assign in_data_pe${r}${c}[${neigh}] = '0;
        %else:
  assign in_data_pe${r}${c}[${neigh}] = out_data_pe${r+dr}${c+dc};
        %endif
      %endfor
  // SELF is not fed through the operand mux (self-loopback is wired directly to the FU); tie explicitly to avoid an undriven slot
  assign in_data_pe${r}${c}[SELF] = '0;
  // DELAY_OP is driven locally inside pe_dae (overwritten with the selected delay operand); tie explicitly to avoid an undriven slot
  assign in_data_pe${r}${c}[DELAY_OP] = '0;

    %endfor
  %endfor



  ////////////////////////////////////
  //     DAE: Delay Ops assignments //
  ////////////////////////////////////
  %for r in range(n_pea_rows):
    %for c in range(n_pea_cols):
      %for idx, neigh in enumerate(pattern_neigh_pe):
        <% dr, dc = neigh_offsets[neigh] %>
        %if (r + dr) < 0 or (c + dc) < 0 or (r + dr) >= n_pea_rows or (c + dc) >= n_pea_cols:
  assign in_delay_op${r}${c}[${idx}] = '0;
        %else:
  assign in_delay_op${r}${c}[${idx}] = out_delay_op${r+dr}${c+dc};
        %endif
      %endfor
    %endfor
  %endfor




  ////////////////////////////////
  //     DAE: PE Instances      //
  ////////////////////////////////
  %for r in range(n_pea_rows):
    %for c in range(n_pea_cols):
      <% is_acc_pe = (int(r) * int(n_pea_cols) + int(c)) in acc_pes %>
      %if is_acc_pe:
  pe_dae_part_gemm_acc pe_dae_part_gemm_acc_${r}${c} (
      .acc_match_i(acc_match_i[${r}]),
      %else:
  pe_dae pe_dae_${r}${c} (
      %endif
      .clk_i(clk_i),
      .rst_n_i(rst_n_i),
      .start_d_i(start_d_i),
      .pe_op_i(in_data_pe${r}${c}),
      %if format_full == 1:
      .acc_match_i(acc_match_i[${r}]),
      %endif
      %if has_delay_pe == 1:
      .neigh_delay_op_i(in_delay_op${r}${c}),
      .delay_op_o(out_delay_op${r}${c}),
      %endif
      .ctrl_pe_i(ctrl_pea_i[${r}][${c}]),
      .pe_res_o(out_data_pe${r}${c})
  );
    %endfor
  %endfor


endmodule
