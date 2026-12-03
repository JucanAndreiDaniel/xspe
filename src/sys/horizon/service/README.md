<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# src/sys/horizon/service: Horizon's services

Package `SYS.HORIZON.SERVICE`. Each service is a file of `defservice`
forms (src/sys/horizon/ipc/iface.lisp): the bodies of its IPC commands, on
the interface table that `tools/swipcgen` generates from ScarletNX's
`.swipc` files (src/sys/horizon/ipc/gen/ifaces.lisp). The IPC area
(src/sys/horizon/ipc/README.md) loads this area before its `dispatch.lisp`,
which makes each interface's dispatch from the bodies. The behaviour is
ScarletNX's (`src/nx/hle/services/`, [SCARLETNX]).

| File | What |
|---|---|
| `package.lisp` | `SYS.HORIZON.SERVICE` |
| `sm.lisp` | `sm:`: GetServiceHandle (a stand-in for a service the kit does not have), RegisterService, UnregisterService, their TIPC forms; sm's results |
| `set.lisp` | `set` and `set:sys`: the 18 languages, the region, the nickname, the firmware version 12.1.0, the settings of the run (`services-reset`); the settings result |

To add a service: add its `.swipc` file to `XSPE_SWIPCGEN_ARGS`
(cmake/horizon.cmake), run the target `horizon_ipc_gen`, then write a file
of `defservice` forms here and add it to `files.cmake`. A command with no
body is answered as a stub and counted (src/sys/horizon/ipc/README.md).

Not ported yet: the key code maps of set (GetKeyCodeMap), the other
services.

Tests: `horizon_ipc` and `horizon_ipc_run` (tests/sys/horizon,
src/sys/horizon/ipc/README.md).
