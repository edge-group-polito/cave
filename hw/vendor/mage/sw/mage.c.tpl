#include <stddef.h>
#include <stdint.h>

#include "mage_regs.h"
#include "mage_cva6.h"
#include "mage.h"

void write_mage_register(uint32_t p_val, uintptr_t p_addr, uint32_t p_mask, uint8_t p_sel){
  /*
   * An intermediate variable "value" is used to prevent writing twice into
   * the register.
   */
  volatile uint32_t *reg = (volatile uint32_t *)p_addr;
  uint32_t value = *reg;
  value &= ~(p_mask << p_sel);
  value |= (p_val & p_mask) << p_sel;
  *reg = value;
}

/**
 * @brief Sets the PEA configuration.
 *
 * @param mage_pea_cfg The PEA configuration array that contains the configuration for each PE.
 */
void mage_set_pea_cfg(uint32_t mage_pea_cfg[MAGE_PEA_ROWS][MAGE_PEA_COLS][KMEM_SIZE]){
  for(uint8_t i = 0; i < MAGE_PEA_ROWS; i++){
    for(uint8_t j = 0; j < MAGE_PEA_COLS; j++){
      for(uint8_t k = 0; k < KMEM_SIZE; k++){
        mage_set_pe_cfg(mage_pea_cfg[i][j][k], i, j, k);
      }
    }
  }
}

/**
 * @brief Sets the configuration for a specific PE.
 *
 * @param pe_cfg The PE configuration value.
 * @param pe_row The row index of the PE.
 * @param pe_col The column index of the PE.
 * @param time The time instant for configuration pe_cfg.
 */
void mage_set_pe_cfg(uint32_t pe_cfg, uint8_t pe_row, uint8_t pe_col, uint8_t time){
  (void)time;
  volatile uint32_t *mage_pe_cfg = ((volatile uint32_t *)(MAGE_PEA_CFG_START_ADDR)) + pe_row * MAGE_PEA_COLS + pe_col;
  write_mage_register(pe_cfg, (uintptr_t)mage_pe_cfg, 0xFFFFFFFF, 0);
}

/**
 * @brief Set the PEA constants.
 *
 * @param pea_constants PEA constants array.
 */
void mage_set_pea_constants(uint32_t pea_constants[MAGE_PEA_ROWS][MAGE_PEA_COLS]){
  for(int i = 0; i < MAGE_PEA_COLS; i++){
    for(int j = 0; j < MAGE_PEA_ROWS; j++){
      mage_set_pe_constant(pea_constants[j][i], j, i);
    }
  }
}

/**
 * @brief Sets a specific constant for a PE.
 *
 * @param pea_constant The constant value.
 * @param reg The register index.
 */
void mage_set_pe_constant(uint32_t pe_constant, uint8_t pe_row, uint8_t pe_col){
  volatile uint32_t *mage_pea_constants = (volatile uint32_t *)(MAGE_PEA_CONSTANTS_START_ADDR);
  mage_pea_constants += pe_row * MAGE_PEA_COLS + pe_col;
  write_mage_register(pe_constant, (uintptr_t)mage_pea_constants, 0xFFFFFFFF, 0);
}

////////////////////////////////////////////////////////////////
//                                                            //
//                          DAE Mage                          //
//                                                            //
////////////////////////////////////////////////////////////////

/**
 * @brief Start the CGRA.
 */
void mage_start(void){
  asm volatile("fence rw, rw" ::: "memory");
  volatile uint32_t *mage_start = (volatile uint32_t *)(MAGE_STATUS_START_ADDR);
  *mage_start = 1U << MAGE_STATUS_START_BIT;
}

/**
 * @brief Check if the CGRA has finished execution.
 * 
 * @return uint32_t 1 if finished, 0 otherwise.
 */
uint32_t is_mage_finished(void)
{
  volatile uint32_t *mage_status = (volatile uint32_t *)(MAGE_STATUS_START_ADDR);
  return (*mage_status >> MAGE_STATUS_DONE_BIT) & 0x1;
}

/**
 * @brief Waits until Mage has finished its operation.
 */
void mage_wait_done(void){
  while(!is_mage_finished());
  asm volatile("fence rw, rw" ::: "memory");
}


/**
 * @brief Sets the Iteration Interval (II).
 * 
 * @param ii The II to set.
 */
void mage_set_ii(uint8_t ii){
  volatile uint32_t *mage_gen_cfg = (volatile uint32_t *)(MAGE_GEN_CFG_START_ADDR);
  //ii is the 4 least significant bits
  *mage_gen_cfg = (*mage_gen_cfg & 0xFFFFFFF0) | ii;
}

/**
 * @brief Sets Static/Time-multiplexed mode for AGE-PEA-OutSelectors-Xbars (from LSBs to MSBs)
 * 
 * @param snt The 4 bits to set the mode for the 4 components.
 */
void mage_set_snt(uint32_t snt){
  volatile uint32_t *mage_gen_cfg = (volatile uint32_t *)(MAGE_GEN_CFG_START_ADDR);
  *mage_gen_cfg = (*mage_gen_cfg & 0xFFFFFF0F) | (snt << 4);
}

/**
 * @brief Sets information related to accumulationmode.
 * 
 * @param mode Vector mode for the accumulation (8, 16, 32 bits)
 */
void mage_set_acc_mode(uint32_t mode){
  volatile uint32_t *mage_gen_cfg = (volatile uint32_t *)(MAGE_GEN_CFG_START_ADDR);
  if(mode == 8){
    *mage_gen_cfg = *mage_gen_cfg | 0x0000100;
  }else if(mode == 16){
    *mage_gen_cfg = *mage_gen_cfg | 0x0000200;
  }
}

/**
 * @brief Sets the blocksize for the address map of Mage SpM.
 * 
 * @param blocksize The blocksize to set.
 */
void mage_set_address_map_blocksize(uint32_t blocksize){
  volatile uint32_t *mage_block_size = (volatile uint32_t *)(MAGE_BLOCK_SIZE_START_ADDR);
  *mage_block_size = blocksize & 0x7;
}


/**
 * @brief Sets CPU XOR-like interleaving access mode for Mage SpM.
 * 
 * @param enable 1 to enable CPU XOR-like mode, 0 to disable.
 */
void mage_set_cpu_xor_mode(uint32_t enable){
  volatile uint32_t *mage_block_size = (volatile uint32_t *)(MAGE_BLOCK_SIZE_START_ADDR);
  uint32_t val = *mage_block_size;
  if (enable) {
    val |= (1U << 2);
  } else {
    val &= ~(1U << 2);
  }
  *mage_block_size = val;
}


/**
 * @brief Sets the general configuration bits for Mage.
 * 
 * @param cfg_bits The configuration bits to set.
 */
void mage_set_general_cfg_bits(uint32_t cfg_bits){
  volatile uint32_t *mage_gen_cfg = (volatile uint32_t *)(MAGE_GEN_CFG_START_ADDR);
  *mage_gen_cfg = cfg_bits;
}

/**
 * @brief Sets per-stream XOR addressing mode for conflict-free NTT.
 * 
 * @param stream_xor_mask Bitmask where bit s enables XOR addressing for Stream s.
 */
void mage_set_stream_xor_mode(uint32_t stream_xor_mask){
  volatile uint32_t *mage_stream_xor_mode = (volatile uint32_t *)(MAGE_STREAM_XOR_MODE_START_ADDR);
  *mage_stream_xor_mode = stream_xor_mask;
}

%if kernel_len != 1:
/**
 * @brief Sets each PE control mode (static or time-multiplexed).
 * 
 * @param pea_control_snt The PEA control mode. Each bit sets the mode of a PE in row-major order.
 */
void mage_set_pea_control_snt(uint32_t pea_control_snt){
  volatile uint32_t *mage_pea_control_snt = (volatile uint32_t *)(MAGE_PEA_CONTROL_SNT_ADDR);
  *mage_pea_control_snt = pea_control_snt;
}
%endif

/**
 * @brief Sets the Initial Loop Bounds (ILB) value for the Hardware Loops.
 * 
 * @param ilb The ILB value to set. Each 8 bits correspond to the ILB value for a different loop from the inner one.
 */
void mage_set_ilb(uint8_t ilb[MAGE_NUM_HWLP]){
  for(int i = 0; i < MAGE_NUM_HWLP; i++){
    write_mage_register(ilb[i], MAGE_ILB_HWL_START_ADDR, 0xFF, 8*i);
  }
}

/**
 * @brief Sets the Final Loop Bounds (FLB) value for the Hardware Loops.
 * 
 * @param flb The FLB value to set. Each 8 bits correspond to the ILB value for a different loop from the inner one.
 */
void mage_set_flb(uint8_t flb[MAGE_NUM_HWLP]){
  for(int i = 0; i < MAGE_NUM_HWLP; i++){
    write_mage_register(flb[i], MAGE_FLB_HWL_START_ADDR, 0xFF, 8*i);
  }
}

/**
 * @brief Sets the increment values for the Hardware Loops.
 * 
 * @param li The increment values to set. Each 8 bits correspond to the increment value for a different loop from the inner one.
 */
void mage_set_li(uint8_t li[MAGE_NUM_HWLP]){
  for(int i = 0; i < MAGE_NUM_HWLP; i++){
    write_mage_register(li[i], MAGE_LI_HWL_START_ADDR, 0xFF, 8*i);
  }
}

/**
 * @brief Sets the strides for all Address Generation Engines (AGEs).
 * 
 * @param strides strides to set.
 */
void mage_set_all_age_strides(uint32_t strides[MAGE_N_AGES]){
  volatile uint32_t* start_addr_strides = (volatile uint32_t*)(MAGE_STRIDES_START_ADDR);
  for(int i = 0; i < MAGE_N_AGES; i++){
      *start_addr_strides = strides[i];
      start_addr_strides += 1;
  }
}

/**
 * @brief Sets the strides for an Address Generation Engine (AGE).
 * 
 * @param stream_id The stream ID.
 * @param age_id The age ID.
 * @param strides strides to set.
 */
void mage_set_age_strides(uint32_t stream_id, uint32_t age_id, uint32_t strides){
  volatile uint32_t* start_addr_strides = (volatile uint32_t*)(MAGE_STRIDES_START_ADDR);
  start_addr_strides += stream_id * MAGE_N_AGE_PER_STREAM + age_id;
  *start_addr_strides = strides;
}

%if kernel_len != 1:
/**
 * @brief Sets the Prolog-Kernel-Epilog (PKE) value.
 * 
 * @param p The Prolog value.
 * @param k The Kernel value.
 * @param e The Epilog value.
 * @param len_dfg The length of the DFG.
 */
void mage_set_pke(uint8_t p, uint8_t k, uint8_t e, uint8_t len_dfg){
  volatile uint32_t *mage_pke = (volatile uint32_t *)(MAGE_PKE_START_ADDR);
  *mage_pke = (*mage_pke & 0xFFFFFFF0) | (p << 0);
  *mage_pke = (*mage_pke & 0xFFFFFF0F) | (k << 4);
  *mage_pke = (*mage_pke & 0xFFFFF0FF) | (e << 8);
  *mage_pke = (*mage_pke & 0xFFF00FFF) | (len_dfg << 12);
}
%endif

/**
 * @brief Sets the AGE configuration.
 * 
 * @param mage_mage_cfg The AGE configuration array that contains the configuration for each AGE.
 */
void mage_set_mage_cfg(uint32_t mage_mage_cfg[MAGE_N_STREAMS][MAGE_N_AGE_PER_STREAM][KMEM_SIZE]){
  volatile uint32_t *mage_mage_cfg_idx = (volatile uint32_t *)(MAGE_MAGE_CFG_START_ADDR);
  for(int i = 0; i < MAGE_N_STREAMS; i++){
    for(int j = 0; j < MAGE_N_AGE_PER_STREAM; j++){
      for(int k = 0; k < KMEM_SIZE; k++){
        *mage_mage_cfg_idx = mage_mage_cfg[i][j][k];
        mage_mage_cfg_idx++;
      }
    }
  }
}

/**
 * @brief Sets the configuration for a specific AGE.
 * 
 * @param age_cfg The AGE configuration value.
 * @param stream_id The stream ID.
 * @param age_id The age ID.
 * @param time_kernel The time instant of the kernel in which the configuration is applied.
 */
void mage_set_age_cfg(uint32_t age_cfg, uint32_t stream_id, uint32_t age_id, uint32_t time_kernel){
  volatile uint32_t *mage_mage_cfg = (volatile uint32_t *)(MAGE_MAGE_CFG_START_ADDR);
  mage_mage_cfg += (stream_id * MAGE_N_AGE_PER_STREAM + age_id) * KMEM_SIZE + time_kernel;
  *mage_mage_cfg = age_cfg;
}

/**
 * @brief Sets the selectors for the outputs of PEA.
 * 
 * @param sel_out_pea The selectors array for PEA.
 */
void mage_set_sel_out_pea(uint32_t sel_out_pea[SEL_OUT_PEA_SIZE]){
  volatile uint32_t *mage_sel_out_pea_idx = (volatile uint32_t *)(MAGE_SEL_OUT_PEA_START_ADDR);
  for(int i = 0; i < SEL_OUT_PEA_SIZE; i++){
    *mage_sel_out_pea_idx = sel_out_pea[i];
    mage_sel_out_pea_idx++;
  }
}

/**
 * @brief Sets the selectors for the outputs of PEA.
 * 
 * @param sel_out_pea The selectors array for PEA.
 */
void mage_set_sel_out_pea_reg(uint32_t sel_out_pea, uint32_t reg){
  volatile uint32_t *mage_sel_out_pea = (volatile uint32_t *)(MAGE_SEL_OUT_PEA_START_ADDR);
  mage_sel_out_pea += reg;
  *mage_sel_out_pea = sel_out_pea;
}

/**
 * @brief Sets the Load Stream.
 * 
 * @param load_stream The Load Stream.
 */
void mage_set_load_stream(uint32_t load_stream[LOAD_STREAM_SIZE]){
  volatile uint32_t *mage_load_stream_idx = (volatile uint32_t *)(MAGE_LOAD_AGE_SEL_ADDR);
  for(int i = 0; i < LOAD_STREAM_SIZE; i++){
    *mage_load_stream_idx = load_stream[i];
    mage_load_stream_idx++;
  }
}

/**
 * @brief Sets a specific register for the Load Stream.
 * 
 * @param load_stream The Load Stream.
 * @param reg The register index.
 */
void mage_set_load_stream_reg(uint32_t load_stream, uint32_t reg){
  volatile uint32_t *mage_load_stream_idx = (volatile uint32_t *)(MAGE_LOAD_AGE_SEL_ADDR);
  mage_load_stream_idx += reg;
  *mage_load_stream_idx = load_stream;
}

/**
 * @brief Sets the Store Stream.
 * 
 * @param store_stream The Store Stream.
 */
void mage_set_store_stream(uint32_t store_stream[STORE_STREAM_SIZE]){
  volatile uint32_t *mage_store_stream_idx = (volatile uint32_t *)(MAGE_PEA_DMEM_SEL_ADDR);
  for(int i = 0; i < STORE_STREAM_SIZE; i++){
    *mage_store_stream_idx = store_stream[i];
    mage_store_stream_idx++;
  }
}

/**
 * @brief Sets a specific register for the Store Stream.
 * 
 * @param store_strean The Store Stream.
 * @param reg The register index.
 */
void mage_set_store_stream_reg(uint32_t store_stream, uint32_t reg){
  volatile uint32_t *mage_store_stream_idx = (volatile uint32_t *)(MAGE_PEA_DMEM_SEL_ADDR);
  mage_store_stream_idx += reg;
  *mage_store_stream_idx = store_stream;
}