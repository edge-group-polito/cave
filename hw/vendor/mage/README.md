# Mage: a decoupled access-execute CGRA tailored for static control kernels

Mage is a Coarse-Grained Reconfigurable Architecture (CGRA) designed to accelerate static control kernels (i.e. kernels whose control flow does not feature data-dependent branches and can be determined at compile-time) by decoupling memory access from actual data computation. By offloading memory access management to a dedicated Address Generation Unit (AGU), Mage allows its Processing Element Array (PEA) to focus exclusively on data processing.

![Mage Architecture Overview](doc/images/Mage.png)

## About

Modern applications in the signal processing and machine learning domains demand architectures that combine flexibility with energy efficiency. At kernel level, static control flow and affine memory access patterns are key characteristics of these applications. While CGRAs can combine flexibility with energy efficiency, traditional approaches to these architectures often overlook a fundamental question: *can a subset of applications be identified that would benefit most from CGRA acceleration?*

Mage focuses on static control kernels as, thanks to their key characteristics (i.e. *static control flow*
and *affine memory access patterns*) they are particularly well-suited for CGRA acceleration. In addition, Mage leverages the *Decoupled Access-Execute* computation paradigm, which allows Mage to employ a dedicated unit (the AGU) tailored for address computation. By imposing a well-defined data layout (*Generalised Memory Partitioning Scheme (GMP)*) within the internal multi-bank Scratchpad Memory (SpM), multiple Address Generation Engines (AGE) inside Mage's AGU can access the SpM without incurring in conflict, thus achieving high bandwidth towards the PEA, which only focuses on data-related computation.

## Architecture Overview

The main components of Mage are the following:

### 1. Address Generation Unit (AGU)
It is in charge of computing addresses to access the internal multi-bank scratchpad memory, and it consists of:

- **Hardware Loop Unit (HLU):**  
  The HLU computes iteration variables (IVs) for up to four nested loops, which are essential for generating the affine address patterns typical of SCPs.
- **Address Generation Engines (AGEs):**  
  AGEs are configured via a 32-bit word to compute GMP-compliant addresses for up to 4D access to arrays.
- **Control and Dispatch:**  
  A Hardware Loop Dispatcher Unit (HLDU) selects the appropriate IVs from the Hardware Loop Register File (HLRF) and directs them to the AGEs. This mechanism ensures that load/store operations are issued correctly based on the control flow dictated by the IVs.

### 2. Processing Element Array (PEA)
- **2D Mesh Structure:**  
  The PEA is a grid of lightweight processing elements, each with a configurable functional unit. The PEs are designed to perform arithmetic and bitwise operations on 32-bit data. They also provide support for packed SIMDY operations on reduced-precision (8 or 16 bit-wide) operands.

### 3. Crossbars and Data Streams
- **Interconnection Strategy:**  
  Instead of a fully connected crossbar system, Mage employs smaller crossbar subsystems that link groups of AGEs, memory banks, and PEA I/O registers. This grouping facilitates the formation of distinct data streams for load and store operations, ensuring that address and data paths are efficiently managed with minimal conflict.

### 4. Multi-Bank Memory Subsystem
- **Generalized Memory Partitioning (GMP):**  
  Within the internal scratchpad memory (SpM), arrays are mapped across multiple banks using the GMP scheme, which distributes data blocks in a way that minimizes access conflicts and maximizes memory bandwidth.


## Repository Structure

### SystemVerilog Dependencies
Dependencies are statically included within the `vendor/` directory. The SystemVerilog files originate from:
- `lowRISC/opentitan` @ commit hash: `47a0f4798febd9e53dd131ef8c8c2b0255d8c139`
- `pulp-platform/axi` @ version: `v0.39.11` (`mage_axi_to_detailed_mem.sv`, unified native multi-channel AXI4+ATOP interface)
- `pulp-platform/common_cells` @ version: `v1.38.0` (minimal subset required by `mage_axi_to_detailed_mem` and SRAM)
- `pulp-platform/register_interface` @ version: `v0.4.7` (include headers only)
- `pulp-platform/tech_cells_generic` @ version: `v0.2.11`

However, they have been modified to prevent warnings and errors with Verilator v5.008 (custom version), especially when Mage is integrated into a larger SoC requiring the same files.

### Commands
From the `./` root directory, run:
- `make mage-gen`: Generate the Mage RTL and software headers for the configuration specified by `MAGE_CFG_HJSON` (e.g. `make mage-gen MAGE_CFG_HJSON=config/dae/cfg_ntt_4u_3stream.hjson`). This also records the active configuration into `sw/mage.h` (`// MAGE_CFG_HJSON = ...` and `#define MAGE_CFG_HJSON ...`).
- `make flist`: Generate `Flist.mage` for local Verilator compilation from the `Bender.yml` file.
- `make vericheck-lite`: Lint-check all generated SystemVerilog files with Verilator (`verilator_lint.log`). Note: the `waivers.vlt` file is intentionally left empty to report all warnings.
- `make vericheck`: Compile and run the standalone 64-bit native AXI4 Verilator BFM testbench (`tb_mage_axi64_top`, verifying unified CSR+SpM routing, 1.00 beat/cycle burst throughput, conflict arbitration, dual-CSR beats, `EXEC` backpressure, and `SLVERR`).
- `make clean-repo`: Remove build and synthesis directories as well as untracked, git-ignored files.

### Integration into the CVA6-based SoC
Mage exposes a single unified native AXI4+ATOP slave port (`mage_axi_wrapper`) supporting `NumChannels = AxiDataWidth / 32` parallel 32-bit internal access channels across SpM banks and CSR registers. PULP iDMA (`ips/iDMA`, `idma_cva6_top` @ `0x6000_0000` on `slave[2]`) is integrated permanently in the CVA6 SoC, while Mage itself attaches and detaches cleanly:
- At the architectural level, `mage-attach` patches the SoC top-level files to allocate a single contiguous 2 MB `MageBase` window (`0xF000_0000` SpM, `0xF010_0000` CSR), route PLIC interrupt 7, and instantiate `mage_axi_wrapper`.
- At the simulation level, `Flist.mage` is integrated into CVA6's `core/Flist.cva6` (`Flist.idma` is permanently included).

Neither of these actions needs to be performed manually:
- To attach Mage, run `python3 mage-attach` from the parent CVA6 repository. By default, it automatically detects and attaches the configuration generated in `sw/mage.h`. You can also pass `-c <path>` to attach a specific configuration.
- To check current attachment status, run `python3 mage-attach --status` from the parent repository. This reports whether Mage is attached, the active configuration, SpM bank count, memory size, and checks alignment with `sw/mage.h`.
- To detach Mage and restore pristine SoC files, run `python3 mage-detach` from the parent repository.

## Preliminary results

| Commit hash | Area [1] | Notes |
| -------- | ------- | ------- |
| `4360f3b` | $280275.422000$ | Legacy dual AXI-OBI/reg bridges (2U NTT config, Nangate45, $F_{\max}=169.78\text{ MHz}$) |
| Current | $271647.710000$ | Unified native multi-channel AXI4 (`mage_axi_to_detailed_mem`, 2U NTT config, Nangate45, $F_{\max}=171.53\text{ MHz}$) |

[1] Chip area for top module '\mage_axi_wrapper'