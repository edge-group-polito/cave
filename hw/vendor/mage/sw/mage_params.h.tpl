#ifndef _MAGE_PARAMS_H_
#define _MAGE_PARAMS_H_

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef BITFIELD_FIELD32_T_DEFINED
#define BITFIELD_FIELD32_T_DEFINED
typedef struct {
  uint32_t mask;
  uint32_t index;
} bitfield_field32_t;
#endif

#include "mage_regs.h"

%if format_full == 1:
#define MAGE_PARTITIONED 0
%else:
#define MAGE_PARTITIONED 1
%endif

// kernel memory size
#define KMEM_SIZE ${kernel_len}
// number of rows and columns of the PEA array
#define MAGE_PEA_ROWS ${n_pea_rows}
#define MAGE_PEA_COLS ${n_pea_cols}

////////////////////////////////////////////////////////////////
//                            Mage                            //
////////////////////////////////////////////////////////////////
// number of hardware loops
#define MAGE_NUM_HWLP 4
// number of streams
#define MAGE_N_STREAMS ${n_streams}
// number of ages per stream
#define MAGE_N_AGE_PER_STREAM ${n_age_per_stream}
// number of total age
#define MAGE_N_AGES ${n_age_tot}
// number of 32-bit registers used to store the selectors for the output of PEA rows
#define SEL_OUT_PEA_SIZE MAGE_OUT_PEA_SEL_MULTIREG_COUNT
// number of 32-bit registers used to store the configuration of load streams
#define LOAD_STREAM_SIZE MAGE_LOAD_AGE_SEL_MULTIREG_COUNT
// number of 32-bit registers used to store the configuration of store streams
#define STORE_STREAM_SIZE MAGE_PEA_DMEM_SEL_MULTIREG_COUNT

#ifdef __cplusplus
}
#endif

#endif // _MAGE_PARAMS_H_