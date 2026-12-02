# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's tables, generated at build time from a ScarletNX tree (docs/design.md, "Tables of another project":
# not pinned to a ScarletNX commit, as the two repositories change at different times, and the output not
# committed). XSPE_SCARLETNX_DIR names the tree:
#   <build>/gen/svc.lisp   the SVC table (tools/svcgen) from src/nx/hle/svc/hos.svc
# The Switch (XSPE_MACHINE=nx) needs it; another build without it leaves the table and its tests out.
set(XSPE_SCARLETNX_DIR "" CACHE PATH "a ScarletNX checkout, the input of the Horizon tables and of sailscaf (not pinned)")
set(XSPE_SVC_LISP)
if(XSPE_SCARLETNX_DIR)
    set(XSPE_HOS_SVC ${XSPE_SCARLETNX_DIR}/src/nx/hle/svc/hos.svc)
    if(NOT EXISTS ${XSPE_HOS_SVC})
        message(FATAL_ERROR "XSPE_SCARLETNX_DIR=${XSPE_SCARLETNX_DIR}: no src/nx/hle/svc/hos.svc")
    endif()
    add_subdirectory(${PROJECT_SOURCE_DIR}/tools/svcgen)
    set(XSPE_SVC_LISP ${XSPE_GEN_DIR}/svc.lisp)
    add_custom_command(OUTPUT ${XSPE_SVC_LISP}
        COMMAND svcgen --out ${XSPE_SVC_LISP} ${XSPE_HOS_SVC}
        DEPENDS svcgen ${XSPE_HOS_SVC}
        COMMENT "svcgen: the SVC table from ScarletNX's hos.svc"
        VERBATIM)
    add_custom_target(horizon_svc ALL DEPENDS ${XSPE_SVC_LISP})
elseif(XSPE_MACHINE STREQUAL "nx")
    message(FATAL_ERROR "XSPE_MACHINE=nx needs -DXSPE_SCARLETNX_DIR=<a ScarletNX checkout>: its tables are generated from it")
endif()
