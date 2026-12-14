// Copyright 2026 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: cave.sv
// Description: CAVE top-level module: X-ALP's MCU (core_v_mcu) with its pad
//              ring, reset synchronizer and pad control (as X-ALP's x_alp), and
//              the Mage CGRA on its external AXI slave port. The DRAM port of
//              the last-level cache is exposed to the board wrapper.

<%!
    from pads.pin import Input, Output, Inout, PinDigital, Asignal
%>
<%
    attribute_bits = xheep.get_padring().attributes.get("bits")
    any_muxed_pads = xheep.get_padring().num_muxed_pads() > 0
    analog_signal_pads = [pad for pad in xheep.get_padring().pad_list if any(isinstance(pin, Asignal) for pin in pad.pins)]
    # One top-level port per pad, named as in x_alp
    pad_ports = []
    for pad in xheep.get_padring().pad_list:
        has_in = any(isinstance(pin, Input) for pin in pad.pins)
        has_out = any(isinstance(pin, Output) for pin in pad.pins)
        has_inout = any(isinstance(pin, Inout) for pin in pad.pins)
        if not (has_in or has_out or has_inout):
            continue
        suffix = "io" if has_inout or (has_in and has_out) else ("i" if has_in else "o")
        pad_ports.append((pad, suffix))
%>
module cave (
    // DRAM interface (last-level cache master port)
    output core_v_mcu_pkg::axi_llc_req_t ext_llc_req_o,
    input  core_v_mcu_pkg::axi_llc_rsp_t ext_llc_rsp_i,

    // Test mode
    input logic test_mode_i,

    // Exit interface
    output logic [31:0] exit_value_o,

    // Pads
% for pad, suffix in pad_ports:
    inout wire ${pad.pins[0].rtl_name()}${suffix}${"" if loop.last else ","}
% endfor
);

  // ---------------
  // PADS AND SIGNALS
  // ---------------

  // core_v_mcu input/output pins
% for pad in xheep.get_padring().pad_list:
  % for pin in pad.pins:
    % if isinstance(pin, PinDigital):
  logic ${pin.rtl_name()}in_x, ${pin.rtl_name()}out_x, ${pin.rtl_name()}oe_x;
    % endif
  % endfor
  % if len(pad.pins) > 1 and any(isinstance(pin, PinDigital) for pin in pad.pins):
  logic ${pad.pins[0].rtl_name()}in_x_muxed, ${pad.pins[0].rtl_name()}out_x_muxed, ${pad.pins[0].rtl_name()}oe_x_muxed;
  % endif
% endfor

% for pin in xheep.get_padring().pin_list:
  % if isinstance(pin, Input):
  assign ${pin.rtl_name()}out_x = 1'b0;
  assign ${pin.rtl_name()}oe_x  = 1'b0;
  % endif
  % if isinstance(pin, Output):
  assign ${pin.rtl_name()}oe_x = 1'b1;
  % endif
% endfor

  // Synchronized reset
  logic rst_ngen;

  // Pad control
  core_v_mcu_pkg::reg_req_t pad_req;
  core_v_mcu_pkg::reg_rsp_t pad_resp;
% if attribute_bits != None:
  logic [core_v_mcu_pkg::NUM_PAD-1:0][${attribute_bits}] pad_attributes;
% endif
% if any_muxed_pads:
  logic [core_v_mcu_pkg::NUM_PAD-1:0][${xheep.get_padring().get_muxed_pad_select_width()-1}:0] pad_muxes;
% endif

  // External AXI slave (Mage)
  core_v_mcu_pkg::axi_slv_req_t ext_slv_req;
  core_v_mcu_pkg::axi_slv_rsp_t ext_slv_rsp;

  // Mage's kernel-done interrupt is PLIC source EXT_INTR_0
  logic mage_intr;
  logic [core_v_mcu_pkg::NEXT_INT_RND-1:0] ext_intr;

  always_comb begin
    ext_intr    = '0;
    ext_intr[0] = mage_intr;
  end

  // External power domains: ideal power switches, the ack follows the switch
  power_manager_pkg::power_manager_out_t [core_v_mcu_pkg::NUM_EXT_PD_RND-1:0] ext_pwr_ctrl;
  power_manager_pkg::power_manager_in_t  [core_v_mcu_pkg::NUM_EXT_PD_RND-1:0] ext_pwr_ack;

  for (genvar i = 0; i < core_v_mcu_pkg::NUM_EXT_PD_RND; i++) begin : gen_ext_pwr_ack
    assign ext_pwr_ack[i].pwrgate_ack_n = ext_pwr_ctrl[i].pwrgate_en_n;
  end

  // --------------
  // SYSTEM MODULES
  // --------------

  // Reset synchronizer
  rstgen rstgen_i (
      .clk_i      (clk_in_x),
      .rst_ni     (rst_nin_x),
      .test_mode_i(1'b0),
      .rst_no     (rst_ngen),
      .init_no    ()
  );

  // MCU. External masters and register interface stay idle.
  core_v_mcu u_core_v_mcu (
% for pin in xheep.get_padring().get_connected_pins():
  % if pin.module == "core_v_mcu":
    % if isinstance(pin, (Input, Inout)):
      .${pin.rtl_name()}i(${pin.rtl_name()}in_x),
    % endif
    % if isinstance(pin, (Output, Inout)):
      .${pin.rtl_name()}o(${pin.rtl_name()}out_x),
    % endif
    % if isinstance(pin, Inout):
      .${pin.rtl_name()}oe_o(${pin.rtl_name()}oe_x),
    % endif
  % endif
% endfor
      .rst_ni        (rst_ngen),
      .boot_select_i (1'b0),
      .exit_value_o  (exit_value_o),
      .test_mode_i   (test_mode_i),
      .ext_slv_req_o (ext_slv_req),
      .ext_slv_rsp_i (ext_slv_rsp),
      .ext_mst_req_i ('0),
      .ext_mst_rsp_o (),
      .ext_reg_req_o (),
      .ext_reg_rsp_i ('0),
      .ext_llc_req_o (ext_llc_req_o),
      .ext_llc_rsp_i (ext_llc_rsp_i),
      .ext_intr_i    (ext_intr),
      .ext_pwr_ctrl_o(ext_pwr_ctrl),
      .ext_pwr_ack_i (ext_pwr_ack)
  );

  // Mage decodes fixed addresses inside the ext_slaves region (0xF0000000):
  // scratchpad at 0xF0000000, registers at 0xF0100000
  mage_axi_wrapper #(
      .AxiAddrWidth(core_v_mcu_pkg::AxiAddrWidth),
      .AxiDataWidth(core_v_mcu_pkg::AxiDataWidth),
      .AxiIdWidth  (core_v_mcu_pkg::AxiSlvIdWidth),
      .AxiUserWidth(core_v_mcu_pkg::AxiUserWidth),
      .axi_req_t   (core_v_mcu_pkg::axi_slv_req_t),
      .axi_rsp_t   (core_v_mcu_pkg::axi_slv_rsp_t)
  ) u_mage_axi_wrapper (
      .clk_i      (clk_in_x),
      .rst_ni     (rst_ngen),
      .axi_req_i  (ext_slv_req),
      .axi_rsp_o  (ext_slv_rsp),
      .mage_intr_o(mage_intr)
  );

  // --------
  // PAD RING
  // --------

  pad_ring pad_ring_i (
% for pad, suffix in pad_ports:
<%
    pin0_name = pad.pins[0].rtl_name()
    muxed_string = "_muxed" if pad.is_muxed() else ""
%>\
  % if suffix == "io":
      .${pin0_name}i(${pin0_name}out_x${muxed_string}),
      .${pin0_name}oe_i(${pin0_name}oe_x${muxed_string}),
      .${pin0_name}o(${pin0_name}in_x${muxed_string}),
      .${pin0_name}io(${pin0_name}io),
  % elif suffix == "i":
      .${pin0_name}o(${pin0_name}in_x${muxed_string}),
      .${pin0_name}io(${pin0_name}i),
  % else:
      .${pin0_name}i(${pin0_name}out_x${muxed_string}),
      .${pin0_name}io(${pin0_name}o${muxed_string}),
  % endif
% endfor
% if len(analog_signal_pads) > 0:
`ifdef SYNTHESIS
  % for pad in analog_signal_pads:
      .${pad.name.lower()}_io,
  % endfor
`endif
% endif
% if attribute_bits != None:
      .pad_attributes_i(pad_attributes)
% else:
      .pad_attributes_i('0)
% endif
  );

% if any_muxed_pads:
  // Pad multiplexers
% endif
% for pad in [pad for pad in xheep.get_padring().pad_list if pad.is_muxed() and any(isinstance(pin, PinDigital) for pin in pad.pins)]:
<% pin0_name = pad.pins[0].rtl_name() %>\
  always_comb begin
  % for pin in pad.pins:
    ${pin.rtl_name()}in_x = ${"1'b1" if pin.attributes.get("active") == "low" else "1'b0"};
  % endfor
    unique case (pad_muxes[core_v_mcu_pkg::PAD_${pad.name.upper()}])
  % for idx, pin in enumerate(pad.pins):
      ${idx}: begin
        ${pin0_name}out_x_muxed = ${pin.rtl_name()}out_x;
        ${pin0_name}oe_x_muxed  = ${pin.rtl_name()}oe_x;
        ${pin.rtl_name()}in_x = ${pin0_name}in_x_muxed;
      end
  % endfor
      default: begin
        ${pin0_name}out_x_muxed = ${pin0_name}out_x;
        ${pin0_name}oe_x_muxed  = ${pin0_name}oe_x;
        ${pin0_name}in_x        = ${pin0_name}in_x_muxed;
      end
    endcase
  end
% endfor

  pad_control #(
      .reg_req_t(core_v_mcu_pkg::reg_req_t),
      .reg_rsp_t(core_v_mcu_pkg::reg_rsp_t),
      .NUM_PAD  (core_v_mcu_pkg::NUM_PAD)
  ) pad_control_i (
      .clk_i    (clk_in_x),
      .rst_ni   (rst_ngen),
      .reg_req_i(pad_req),
      .reg_rsp_o(pad_resp)${"," if any_muxed_pads or attribute_bits != None else ""}
% if attribute_bits != None:
      .pad_attributes_o(pad_attributes)${"," if any_muxed_pads else ""}
% endif
% if any_muxed_pads:
      .pad_muxes_o(pad_muxes)
% endif
  );

endmodule
