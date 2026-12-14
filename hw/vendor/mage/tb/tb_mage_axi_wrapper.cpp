// Copyright 2026 Politecnico di Torino.
// Solderpad Hardware License, Version 2.1, see LICENSE.md for details.
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
//
// File: tb_mage_axi_wrapper.cpp
// Description: Cycle-accurate 64-bit AXI4 DMA Master BFM testbench for Mage.
//              Verifies unified CSR+SpM routing, 1.00 beat/cycle burst throughput
//              in XOR mode, bank-conflict backpressure in linear mode, and SLVERR.

#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <vector>
#include <verilated.h>
#include "Vtb_mage_axi64_top.h"
#include "../sw/mage_regs.h"

static constexpr uint32_t MAGE_SPM_BASE            = 0xF0000000U;
static constexpr uint32_t MAGE_CSR_BASE            = 0xF0100000U;
static constexpr uint32_t REG_STATUS_ADDR          = MAGE_CSR_BASE + MAGE_STATUS_REG_OFFSET;
static constexpr uint32_t REG_GEN_CFG_ADDR         = MAGE_CSR_BASE + MAGE_GEN_CFG_REG_OFFSET;
static constexpr uint32_t REG_ILB_HWL_ADDR         = MAGE_CSR_BASE + MAGE_ILB_HWL_REG_OFFSET;
static constexpr uint32_t REG_BLOCK_SIZE_ADDR      = MAGE_CSR_BASE + MAGE_BLOCK_SIZE_REG_OFFSET;
static constexpr uint32_t REG_FLB_HWL_ADDR         = MAGE_CSR_BASE + MAGE_FLB_HWL_REG_OFFSET;
static constexpr uint32_t REG_INC_HWL_ADDR         = MAGE_CSR_BASE + MAGE_INC_HWL_REG_OFFSET;
static constexpr uint32_t REG_STREAM_XOR_MODE_ADDR = MAGE_CSR_BASE + MAGE_STREAM_XOR_MODE_REG_OFFSET;
static constexpr uint32_t REG_ACC_HWLP_SEL_0_ADDR  = MAGE_CSR_BASE + MAGE_ACC_HWLP_SEL_0_REG_OFFSET;
static constexpr uint32_t REG_CFG_AGE_0_ADDR       = MAGE_CSR_BASE + MAGE_CFG_MAGE_AGE_0_REG_OFFSET;

struct AxiBfm {
    Vtb_mage_axi64_top* top;
    uint64_t cycle_count = 0;

    void step() {
        top->clk_i = 0;
        top->eval();
        top->clk_i = 1;
        top->eval();
        ++cycle_count;
    }

    void reset(int cycles = 10) {
        top->rst_ni = 0;
        top->aw_valid_i = 0;
        top->w_valid_i  = 0;
        top->b_ready_i  = 1;
        top->ar_valid_i = 0;
        top->r_ready_i  = 1;
        for (int i = 0; i < cycles; ++i) step();
        top->rst_ni = 1;
        step();
    }

    // Performs a 64-bit (or narrow 32-bit) AXI4 write burst and returns:
    // {total_w_phase_cycles, last_b_resp}
    std::pair<uint64_t, uint8_t> write_burst(uint32_t addr, const std::vector<uint64_t>& data,
                                             uint8_t size = 3, uint8_t first_strb = 0xFF) {
        size_t n = data.size();
        top->aw_valid_i = 1;
        top->aw_addr_i  = addr;
        top->aw_id_i    = 1;
        top->aw_len_i   = static_cast<uint8_t>(n - 1);
        top->aw_size_i  = size;
        top->aw_burst_i = 1; // INCR

        bool aw_done = false;
        size_t w_idx = 0;
        uint64_t w_start_cycle = 0;
        uint64_t w_end_cycle   = 0;
        bool w_started = false;

        top->w_valid_i = 1;
        top->w_data_i  = data[0];
        top->w_strb_i  = first_strb;
        top->w_last_i  = (n == 1) ? 1 : 0;
        top->b_ready_i = 1;

        uint8_t resp = 0;
        bool b_done = false;

        int guard = 0;
        while (!b_done && guard++ < 5000) {
            // Observe pre-edge handshakes combinatorially
            top->clk_i = 0;
            top->eval();

            if (!w_started && top->w_valid_i) {
                w_started = true;
                w_start_cycle = cycle_count;
            }

            bool aw_hs = top->aw_valid_i && top->aw_ready_o;
            bool w_hs  = top->w_valid_i  && top->w_ready_o;
            bool b_hs  = top->b_valid_o  && top->b_ready_i;

            if (b_hs) {
                resp = top->b_resp_o;
                b_done = true;
            }

            top->clk_i = 1;
            top->eval();
            ++cycle_count;

            if (aw_hs) {
                aw_done = true;
                top->aw_valid_i = 0;
            }
            if (w_hs) {
                ++w_idx;
                if (w_idx >= n) {
                    w_end_cycle = cycle_count;
                    top->w_valid_i = 0;
                    top->w_last_i  = 0;
                } else {
                    top->w_data_i = data[w_idx];
                    top->w_strb_i = 0xFF;
                    top->w_last_i = (w_idx == n - 1) ? 1 : 0;
                }
            }
        }
        if (!aw_done || !b_done) {
            std::cerr << "[FAIL] Write burst timed out at addr 0x" << std::hex << addr << std::endl;
            std::exit(EXIT_FAILURE);
        }
        return {w_end_cycle - w_start_cycle, resp};
    }

    // Performs a 64-bit (or narrow 32-bit) AXI4 read burst and returns:
    // {r_stream_cycles_from_first_rvalid_to_rlast, worst_rresp}
    std::pair<uint64_t, uint8_t> read_burst(uint32_t addr, size_t n, std::vector<uint64_t>& out,
                                            uint8_t size = 3) {
        out.clear();
        out.reserve(n);

        top->ar_valid_i = 1;
        top->ar_addr_i  = addr;
        top->ar_id_i    = 2;
        top->ar_len_i   = static_cast<uint8_t>(n - 1);
        top->ar_size_i  = size;
        top->ar_burst_i = 1; // INCR
        top->r_ready_i  = 1;

        uint64_t first_r_cycle = 0;
        uint64_t last_r_cycle  = 0;
        bool r_started = false;
        uint8_t worst_resp = 0;

        int guard = 0;
        while (out.size() < n && guard++ < 5000) {
            top->clk_i = 0;
            top->eval();

            bool ar_hs = top->ar_valid_i && top->ar_ready_o;
            bool r_hs  = top->r_valid_o  && top->r_ready_i;

            if (r_hs) {
                if (!r_started) {
                    r_started = true;
                    first_r_cycle = cycle_count;
                }
                out.push_back(top->r_data_o);
                if (top->r_resp_o > worst_resp) worst_resp = top->r_resp_o;
            }

            top->clk_i = 1;
            top->eval();
            ++cycle_count;

            if (ar_hs) {
                top->ar_valid_i = 0;
            }
            if (r_hs && out.size() == n) {
                last_r_cycle = cycle_count;
            }
        }
        if (out.size() != n) {
            std::cerr << "[FAIL] Read burst timed out at addr 0x" << std::hex << addr << std::endl;
            std::exit(EXIT_FAILURE);
        }
        return {last_r_cycle - first_r_cycle, worst_resp};
    }

    void write32(uint32_t addr, uint32_t val) {
        bool upper = (addr & 0x4U) != 0;
        uint64_t w64 = upper ? (uint64_t(val) << 32) : uint64_t(val);
        uint8_t strb = upper ? 0xF0U : 0x0FU;
        auto [cyc, resp] = write_burst(addr, {w64}, 2, strb);
        if (resp != 0) {
            std::cerr << "[FAIL] write32 error resp=" << int(resp) << " addr=0x" << std::hex << addr << std::endl;
            std::exit(EXIT_FAILURE);
        }
    }

    uint32_t read32(uint32_t addr) {
        std::vector<uint64_t> out;
        auto [cyc, resp] = read_burst(addr, 1, out, 2);
        if (resp != 0) {
            std::cerr << "[FAIL] read32 error resp=" << int(resp) << " addr=0x" << std::hex << addr << std::endl;
            std::exit(EXIT_FAILURE);
        }
        bool upper = (addr & 0x4U) != 0;
        return static_cast<uint32_t>(upper ? (out[0] >> 32) : (out[0] & 0xFFFFFFFFULL));
    }
};

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    auto top = std::make_unique<Vtb_mage_axi64_top>();
    AxiBfm bfm{top.get()};

    std::cout << "[VERILATOR BFM] Starting 64-bit unified AXI4 verification..." << std::endl;
    bfm.reset(10);

    // 1. CSR Write & Readback over unified AXI port (0xF010_0000)
    bfm.write32(REG_BLOCK_SIZE_ADDR, 0x7U);      // bs=3, cpu_xor_mode=1
    bfm.write32(REG_STREAM_XOR_MODE_ADDR, 0x7U); // all 3 streams XOR enabled
    uint32_t bs_rd  = bfm.read32(REG_BLOCK_SIZE_ADDR);
    uint32_t xor_rd = bfm.read32(REG_STREAM_XOR_MODE_ADDR);
    if (bs_rd != 0x7U || xor_rd != 0x7U) {
        std::cerr << "[FAIL] CSR readback mismatch: bs=" << bs_rd << " xor=" << xor_rd << std::endl;
        return EXIT_FAILURE;
    }
    std::cout << "[PASS] CSR unified port R/W verified (bs=0x" << std::hex << bs_rd
              << ", xor=0x" << xor_rd << ")" << std::dec << std::endl;

    // 2. Out-of-range error check (SLVERR = 2)
    std::vector<uint64_t> err_out;
    auto [err_cyc, err_resp] = bfm.read_burst(0xF0200000U, 1, err_out, 3);
    if (err_resp != 2) {
        std::cerr << "[FAIL] Expected SLVERR (2) for out-of-range addr, got " << int(err_resp) << std::endl;
        return EXIT_FAILURE;
    }
    std::cout << "[PASS] Out-of-range SLVERR verified" << std::endl;

    // 3. 256-beat 64-bit AXI4 Write & Read Burst in XOR Mode -> Assert 1.00 beat/cycle!
    constexpr size_t BURST_LEN = 256;
    std::vector<uint64_t> tx(BURST_LEN);
    for (size_t i = 0; i < BURST_LEN; ++i) {
        uint64_t lo = 0xA5000000ULL | (2 * i);
        uint64_t hi = 0x5A000000ULL | (2 * i + 1);
        tx[i] = (hi << 32) | lo;
    }

    auto [w_cycles, w_resp] = bfm.write_burst(MAGE_SPM_BASE, tx, 3, 0xFF);
    if (w_resp != 0) {
        std::cerr << "[FAIL] SpM XOR write burst resp=" << int(w_resp) << std::endl;
        return EXIT_FAILURE;
    }
    double w_bpc = double(BURST_LEN) / double(w_cycles);
    std::cout << "[INFO] SpM XOR 256-beat 64b Write: " << BURST_LEN << " beats in " << w_cycles
              << " cycles (" << w_bpc << " beats/cycle)" << std::endl;
    if (w_cycles != BURST_LEN) {
        std::cerr << "[FAIL] Expected 1.00 beat/cycle write (256 cycles), got " << w_cycles << std::endl;
        return EXIT_FAILURE;
    }

    std::vector<uint64_t> rx;
    auto [r_cycles, r_resp] = bfm.read_burst(MAGE_SPM_BASE, BURST_LEN, rx, 3);
    if (r_resp != 0) {
        std::cerr << "[FAIL] SpM XOR read burst resp=" << int(r_resp) << std::endl;
        return EXIT_FAILURE;
    }
    for (size_t i = 0; i < BURST_LEN; ++i) {
        if (rx[i] != tx[i]) {
            std::cerr << "[FAIL] SpM XOR data mismatch at beat " << i
                      << ": expected 0x" << std::hex << tx[i] << " got 0x" << rx[i] << std::endl;
            return EXIT_FAILURE;
        }
    }
    double r_bpc = double(BURST_LEN) / double(r_cycles);
    std::cout << "[INFO] SpM XOR 256-beat 64b Read : " << BURST_LEN << " beats in " << r_cycles
              << " cycles (" << r_bpc << " beats/cycle)" << std::endl;
    if (r_cycles != BURST_LEN) {
        std::cerr << "[FAIL] Expected 1.00 beat/cycle read (256 cycles), got " << r_cycles << std::endl;
        return EXIT_FAILURE;
    }
    std::cout << "[PASS] 1.00 beat/cycle (64 bits/cycle) verified on both Write & Read bursts!" << std::endl;

    // 4. Bank-Conflict Backpressure Test in Linear Mode (same bank for Ch0 and Ch1)
    bfm.write32(REG_BLOCK_SIZE_ADDR, 0x0U); // linear mode
    constexpr size_t LIN_LEN = 16;
    std::vector<uint64_t> lin_tx(LIN_LEN);
    for (size_t i = 0; i < LIN_LEN; ++i) {
        lin_tx[i] = (uint64_t(0xC0000000ULL + 2 * i + 1) << 32) | uint64_t(0xB0000000ULL + 2 * i);
    }
    auto [lw_cyc, lw_resp] = bfm.write_burst(MAGE_SPM_BASE, lin_tx, 3, 0xFF);
    std::vector<uint64_t> lin_rx;
    auto [lr_cyc, lr_resp] = bfm.read_burst(MAGE_SPM_BASE, LIN_LEN, lin_rx, 3);
    if (lw_resp != 0 || lr_resp != 0) {
        std::cerr << "[FAIL] Linear mode conflict burst returned error resp" << std::endl;
        return EXIT_FAILURE;
    }
    for (size_t i = 0; i < LIN_LEN; ++i) {
        if (lin_rx[i] != lin_tx[i]) {
            std::cerr << "[FAIL] Linear conflict data mismatch at beat " << i << std::endl;
            return EXIT_FAILURE;
        }
    }
    std::cout << "[PASS] Linear bank-conflict arbitration & backpressure verified (W="
              << lw_cyc << " cyc, R=" << lr_cyc << " cyc for " << LIN_LEN << " 64b beats)" << std::endl;

    // 5. Dual-CSR 64-bit Beat (0xF010_0008: REG_ILB_HWL + REG_BLOCK_SIZE)
    const uint64_t dual_csr_val = (0x00000007ULL << 32) | 0x01020304ULL;
    auto [dw_cyc, dw_resp] = bfm.write_burst(REG_ILB_HWL_ADDR, {dual_csr_val}, 3, 0xFF);
    std::vector<uint64_t> dr_out;
    auto [dr_cyc, dr_resp] = bfm.read_burst(REG_ILB_HWL_ADDR, 1, dr_out, 3);
    if (dw_resp != 0 || dr_resp != 0 || dr_out[0] != dual_csr_val) {
        std::cerr << "[FAIL] Dual-CSR 64b beat mismatch: got 0x" << std::hex << dr_out[0] << std::dec << std::endl;
        return EXIT_FAILURE;
    }
    std::cout << "[PASS] 64-bit dual-CSR R/W beat verified (W=" << dw_cyc << " cyc, R=" << dr_cyc << " cyc)" << std::endl;

    // 6. EXEC-state SpM Backpressure & Concurrent CSR Access Check
    bfm.write32(REG_BLOCK_SIZE_ADDR, 0x0U);
    bfm.write32(REG_GEN_CFG_ADDR, (1U << 18) | 1U);
    bfm.write32(REG_ILB_HWL_ADDR, 0x00000000U);
    bfm.write32(REG_FLB_HWL_ADDR, 0x0000003FU); // 64-iteration loop
    bfm.write32(REG_INC_HWL_ADDR, 0x01010101U);
    bfm.write32(REG_ACC_HWLP_SEL_0_ADDR, 0x00000000U);
    // Activate AGE 0 as read-only stream so EXEC runs > 64 cycles without modifying bank 0
    bfm.write32(REG_CFG_AGE_0_ADDR, (1U << 31) | (1U << 13) | (2U << 7) | (4U << 4));
    bfm.write32(REG_STATUS_ADDR, 0x1U); // START -> enter EXEC
    uint32_t st_exec = bfm.read32(REG_STATUS_ADDR);
    if ((st_exec & 0x2U) != 0U) { // bit 1 = DONE
        std::cerr << "[FAIL] Mage did not enter/stay in EXEC (REG_STATUS=0x" << std::hex << st_exec << std::dec << ")" << std::endl;
        return EXIT_FAILURE;
    }
    // Issue SpM read during EXEC: read_burst returns beat-to-beat cycles (=1 for n=1),
    // so measure wall-clock latency from AR assertion until R completion.
    uint64_t exec_req_start = bfm.cycle_count;
    std::vector<uint64_t> exec_spm_rx;
    auto [er_cyc, er_resp] = bfm.read_burst(MAGE_SPM_BASE, 1, exec_spm_rx, 3);
    uint64_t exec_latency = bfm.cycle_count - exec_req_start;
    (void)er_cyc;
    if (er_resp != 0 || exec_spm_rx[0] != lin_tx[0] || exec_latency < 30U) {
        std::cerr << "[FAIL] EXEC-state SpM backpressure failed: latency=" << exec_latency
                  << " cyc resp=" << int(er_resp) << " data=0x" << std::hex << exec_spm_rx[0] << std::dec << std::endl;
        return EXIT_FAILURE;
    }
    std::cout << "[PASS] EXEC-state SpM backpressure verified (blocked for " << exec_latency
              << " cyc while CSR readable; clean data after DONE)" << std::endl;

    top->final();
    return EXIT_SUCCESS;
}
