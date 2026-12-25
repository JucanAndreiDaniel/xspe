<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/misc/tpmtis` — TCG PC Client TPM 2.0 TIS (FIFO Interface)

Reusable TCG PC Client Platform TPM Profile (PTP) 2.0 FIFO (TIS) interface across 5 localities (`0x0000..0x4FFF`), implementing locality arbitration (`ACCESS`), interrupt control (`INT_ENABLE`, `INT_VECTOR`, `INT_STATUS`), interface capabilities/IDs (`INTF_CAPABILITY`, `INTERFACE_ID`, `DID_VID`, `RID`), the `STS` + `DATA_FIFO` state machine (`Idle`/`Ready`/`Reception`/`Execution`/`Completion`), and a minimal built-in TPM 2.0 command responder with a `notinline` `tpmtis-execute-cmd` hook.

## Specification

- TCG PC Client Platform TPM Profile (PTP) Specification, Family 2.0, Level 00, Version 1.05 Revision 14 (`[TCGPTP]`): Section 5 (FIFO Interface).

## Wiring

Instantiate with `make-tpmtis`, reset with `tpmtis-reset`, and map the 20 KiB (`0x0000..0x4FFF`, within a 32 KiB window) region to `tpmtis-read` / `tpmtis-write`. Machines needing a full TPM 2.0 backend may redefine the `notinline` hook `tpmtis-execute-cmd`.
