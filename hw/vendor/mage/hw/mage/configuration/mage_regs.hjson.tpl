{ name: "mage",
  clock_primary: "clk_i",
  bus_interfaces: [
    { protocol: "reg_iface", direction: "device" }
  ],
  <%import math as m%>
  registers: [
%if dae_cgra == 1:
    { name:     "STATUS",
      desc:     "MAGE-CGRA status",
      swaccess: "rw",
      hwaccess: "hrw",
      resval:   0,
      fields: [
        { bits: "0", 
          name: "START",
          desc: "Start for computation" 
        },
        { bits: "1", 
          name: "DONE",
          desc: "It signals that the computation is finished" 
        },
      ]
    },
    { name:     "GEN_CFG",
      desc:     "General Configuration Bits",
      swaccess: "rw",
      hwaccess: "hro",
      resval:   0,
      fields: [
        { bits: "3:0", 
          name: "II",
          desc: "Initiation interval" 
        },
        { bits: "4:4", 
          name: "S_N_T_AGU",
          desc: "Static/Time-Multiplexed configuration for MAGE" 
        },
        { bits: "5:5", 
          name: "S_N_T_PEA",
          desc: "Static/Time-Multiplexed configuration for MAGE-CGRA" 
        },
        { bits: "6:6", 
          name: "S_N_T_PEA_SEL_OUT_REGS",
          desc: "Static/Time-Multiplexed configuration for MAGE-CGRA" 
        },
        { bits: "7:7", 
          name: "S_N_T_LOAD_STREAM",
          desc: "Static/Time-Multiplexed configuration for MAGE-CGRA" 
        },
        { bits: "8:8", 
          name: "S_N_T_STREAM_STREAM",
          desc: "Static/Time-Multiplexed configuration for MAGE-CGRA" 
        },
%if format_part == 1:
        { bits: "12:9", 
          name: "ACC_VEC_MODE",
          desc: "Vector mode for accumulation" 
        }
%endif
      ]
    },
    { name:     "ILB_HWL",
      desc:     "Initial Loop Bounds for Hardware Loops",
      swaccess: "rw",
      hwaccess: "hro",
      resval:   0,
      fields: [
        { bits: "7:0", 
          name: "ILB_0",
          desc: "Initial Loop Bound for loop 0" 
        },
        { bits: "15:8", 
          name: "ILB_1",
          desc: "Initial Loop Bound for loop 1" 
        },
        { bits: "23:16", 
          name: "ILB_2",
          desc: "Initial Loop Bound for loop 2" 
        },
        { bits: "31:24", 
          name: "ILB_3",
          desc: "Initial Loop Bound for loop 3" 
        },
      ]
    },
    { name:     "BLOCK_SIZE",
      desc:     "Interleaving Block Size and CPU XOR Mode",
      swaccess: "rw",
      hwaccess: "hro",
      resval:   0,
      fields: [
        { bits: "1:0", 
          name: "BS",
          desc: "Interleaving block size" 
        },
        { bits: "2", 
          name: "CPU_XOR_MODE",
          desc: "Enable CPU XOR-like memory access mode" 
        },
      ]
    },
    { name:     "FLB_HWL",
      desc:     "Final Loop Bounds for Hardware Loops",
      swaccess: "rw",
      hwaccess: "hro",
      resval:   0,
      fields: [
        { bits: "7:0", 
          name: "FLB_0",
          desc: "Final Loop Bound for loop 0" 
        },
        { bits: "15:8", 
          name: "FLB_1",
          desc: "Final Loop Bound for loop 1" 
        },
        { bits: "23:16", 
          name: "FLB_2",
          desc: "Final Loop Bound for loop 2" 
        },
        { bits: "31:24", 
          name: "FLB_3",
          desc: "Final Loop Bound for loop 3" 
        },
      ]
    },
    { name:     "INC_HWL",
      desc:     "Increments for Hardware Loops",
      swaccess: "rw",
      hwaccess: "hro",
      resval:   0,
      fields: [
        { bits: "7:0", 
          name: "INC_0",
          desc: "Increment for loop 0" 
        },
        { bits: "15:8", 
          name: "INC_1",
          desc: "Increment for loop 1" 
        },
        { bits: "23:16", 
          name: "INC_2",
          desc: "Increment for loop 2" 
        },
        { bits: "31:24", 
          name: "INC_3",
          desc: "Increment for loop 3" 
        },
      ]
    },
    { name:     "STREAM_XOR_MODE",
      desc:     "Per-stream XOR addressing mode enable for NTT (1 bit per stream)",
      swaccess: "rw",
      hwaccess: "hro",
      resval:   0,
      fields: [
        { bits: "${n_streams-1}:0", 
          name: "STREAM_XOR_MODE",
          desc: "Bit s enables XOR conflict-free addressing for Stream s" 
        },
      ]
    },
%if kernel_len != 1:
    { name:     "PEA_CONTROL_SNT",
      desc:     "Each bit controls the control mode of each pe, static or time-multiplexed",
      swaccess: "rw",
      hwaccess: "hro",
      resval:   0,
      fields: [
        { bits: "31:0"
        }
      ]
    },
%endif
    { multireg:
        { name: "STRIDES",
        desc: "Configuration for AGEs strides",
        count : "${n_age_tot}",
        cname: "STRIDES",
        swaccess: "rw",
        hwaccess: "hro",
        fields: [
        { bits: "7:0", 
          name: "S0",
          desc: "Stride 0" 
        },
        { bits: "15:8", 
          name: "S1",
          desc: "Stride 1" 
        },
        { bits: "23:16", 
          name: "S2",
          desc: "Stride 2" 
        },
        { bits: "31:24",
          name: "S3",
          desc: "Stride 3"
        },
        ],
        }
    },
  %for r in range(int(m.ceil(n_age_tot/8))):
    { name: "ACC_HWLP_SEL_${r}",
        desc: "Configuration for AGEs accumulation slection for hwlp rf",
        swaccess: "rw",
        hwaccess: "hro",
        fields: [
        { bits: "3:0", 
          name: "S0",
          desc: "SEL" 
        },
        { bits: "7:4", 
          name: "S1",
          desc: "SEL" 
        },
        { bits: "11:8", 
          name: "S2",
          desc: "SEL" 
        },
        { bits: "15:12", 
          name: "S3",
          desc: "SEL" 
        },
        { bits: "19:16", 
          name: "S4",
          desc: "SEL" 
        },
        { bits: "23:20", 
          name: "S5",
          desc: "SEL" 
        },
        { bits: "27:24", 
          name: "S6",
          desc: "SEL" 
        },
        { bits: "31:28", 
          name: "S7",
          desc: "SEL" 
        },
        ],
    },
  %endfor
%if kernel_len != 1:
    { name:     "PKE",
      desc:     "Length of Prologue, Kernel and Epilogue execution stage, and number of times for Kernel to be repeated",
      swaccess: "rw",
      hwaccess: "hro",
      resval:   0,
      fields: [
        { bits: "3:0", 
          name: "LEN_P",
          desc: "Length of Prologue execution stage" 
        },
        { bits: "7:4", 
          name: "LEN_K",
          desc: "Length of Kernel execution stage" 
        },
        { bits: "11:8", 
          name: "LEN_E",
          desc: "Length of Epilogue execution stage" 
        },
        { bits: "15:12", 
          name: "LEN_DFG",
          desc: "Lenght of DFG" 
        }
      ]
    },
%endif
%endif
%for r in range(n_pea_rows):
    %for c in range(n_pea_cols):
    { multireg:
        { name: "CFG_PE_${r}${c}",
        desc: "Configuration for MAGE-CGRA PE 00",
        count : "${m.ceil(kernel_len)}",
        cname: "PE_${r}${c}",
        swaccess: "rw",
        hwaccess: "hro",
        fields: [
        { bits: "31:0"
        }
        ],
        }
    },
    %endfor
%endfor
%if dae_cgra == 1:
    { multireg:
        { name: "OUT_PEA_SEL",
        desc: "Selector for output of MAGE PEA Rows",
        count: "${m.ceil(((2*n_pea_rows*m.log2(max(n_pea_cols, 4)))*kernel_len)/32)}",
        cname: "ISOP",
        swaccess: "rw",
        hwaccess: "hro",
        fields: [
        { bits: "31:0"
        }
        ],
        }
    }, 
    { multireg:
        { name: "LOAD_AGE_SEL",
        desc: "Selector of Load AGE for PE_GROUP i and PE_ID j",
        count: "${int(m.ceil(((n_age_tot*m.log2(max(n_age_per_stream,4)))*kernel_len)/32))}",
        cname: "LAS",
        swaccess: "rw",
        hwaccess: "hro",
        fields: [
        { bits: "31:0"
        }
        ],
        }
    },
    { multireg:
        { name: "PEA_DMEM_SEL",
        desc: "Selector of which (PE_GROUP i and PE_ID j) to connect to (BANK_GROUP i and BANK_ID j)",
        count: "${int(m.ceil(((n_age_tot*m.log2(max(n_age_per_stream,4)))*kernel_len)/32))}",
        cname: "PDS",
        swaccess: "rw",
        hwaccess: "hro",
        fields: [
        { bits: "31:0"
        }
        ],
        }
    },
  %for s in range(n_age_tot):
    { multireg:
        { name: "CFG_MAGE_AGE_${s}",
        desc: "Configuration for AGE ${s}",
        count : "${kernel_len}",
        cname: "IM",
        swaccess: "rw",
        hwaccess: "hro",
        fields: [
        { bits: "31:0", 
          name: "AGE_INST",
          desc: "Instruction for AGE ${s}" 
        },
        ],
        }
    },
  %endfor
%endif
    { multireg:
        { name: "PEA_CONSTANTS",
        desc: "PEs constants",
        count : "${n_pea_rows*n_pea_cols}",
        cname: "PEA_CONSTANTS",
        swaccess: "rw",
        hwaccess: "hro",
        fields: [
        { bits: "31:0", 
          name: "CONSTANT",
          desc: "Constant for PE" 
        },
        ],
        }
    },
  ]
}