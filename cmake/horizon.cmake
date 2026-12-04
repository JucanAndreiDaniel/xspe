# SPDX-License-Identifier: GPL-3.0-or-later
# Horizon's tables, generated at build time from a ScarletNX tree (docs/design.md, "Tables of another project":
# not pinned to a ScarletNX commit, as the two repositories change at different times, and the output not
# committed). XSPE_SCARLETNX_DIR names the tree:
#   <build>/gen/svc.lisp   the SVC table (tools/svcgen) from src/nx/hle/svc/hos.svc
# The Switch (XSPE_MACHINE=nx) needs it; another build without it leaves the table and its tests out.
# The IPC interfaces (tools/swipcgen) from its .swipc files, and from the copies xspe keeps, are committed instead
# (src/sys/horizon/ipc/gen/ifaces.lisp), as the ISAs' gen/ files are: the target
# horizon_ipc_gen rewrites the file from the tree, and with XSPE_REGEN the test
# horizon_ipc_regen checks it.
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
    # the IPC interfaces: the shared types first, then each service's file; then the files xspe keeps of its own
    # (src/sys/horizon/service: the .swipc files that ScarletNX removed when it answered them natively, each as
    # its last commit before the removal had it: fs.swipc, time.swipc, pl.swipc; and copies of the files of the
    # services that xspe ports, at the commit docs/refs.md [SCARLETNX] names: acc.swipc, vi.swipc (am.swipc
    # names its IHOSBinderDriver), am.swipc, hid.swipc)
    add_subdirectory(${PROJECT_SOURCE_DIR}/tools/swipcgen)
    set(XSPE_SWIPCGEN_ARGS --root ${XSPE_SCARLETNX_DIR}/src
        nx/hle/services/types.swipc nx/hle/services/sm.swipc nx/hle/services/set.swipc
        --root ${PROJECT_SOURCE_DIR}/src sys/horizon/service/fs.swipc sys/horizon/service/time.swipc
        sys/horizon/service/pl.swipc sys/horizon/service/acc.swipc
        sys/horizon/service/vi.swipc sys/horizon/service/am.swipc sys/horizon/service/hid.swipc CACHE INTERNAL "")
    add_custom_target(horizon_ipc_gen
        COMMAND swipcgen -o ${PROJECT_SOURCE_DIR}/src/sys/horizon/ipc/gen/ifaces.lisp ${XSPE_SWIPCGEN_ARGS}
        COMMENT "swipcgen: src/sys/horizon/ipc/gen/ifaces.lisp from ScarletNX's .swipc files"
        VERBATIM)
elseif(XSPE_MACHINE STREQUAL "nx")
    message(FATAL_ERROR "XSPE_MACHINE=nx needs -DXSPE_SCARLETNX_DIR=<a ScarletNX checkout>: its tables are generated from it")
endif()
