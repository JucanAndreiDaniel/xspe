<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# `src/dev/storage/scsi` — Generic SCSI Target Core & LSI 53C895A / NCR 53C9x ESP HBAs

Reusable SCSI-3 target CDB command engine over `:dev.storage.blk` together with two host bus adapters:

- **Generic SCSI Target (`target.lisp`)**: CDB engine for `TEST UNIT READY`, `REQUEST SENSE`, `INQUIRY` (standard & EVPD pages `00h`/`80h`/`83h`), `READ CAPACITY (10/16)`, `READ (6/10/16)`, `WRITE (6/10/16)`, `MODE SENSE (6/10)`, `SYNCHRONIZE CACHE (10/16)`, `START STOP UNIT`, `PREVENT ALLOW MEDIUM REMOVAL`, and `REPORT LUNS`.
- **LSI/Symbios 53C895A (`hba.lisp`)**: PCI Ultra2 SCSI HBA (`1000:0012`) with declarative register file (`SCNTL0..3`, `SCID/SXFER/SDID`, `SFBR/SOCL/SSID/SBCL`, `DSTAT/SSTAT0..2`, `DSA`, `ISTAT`, `CTEST0..6`, `TEMP`, `DBC/DCMD`, `DNAD`, `DSP`, `DSPS`, `SCRATCHA..J`, `DMODE/DIEN/DCNTL`, `SIEN/SIST`, `STEST0..4`) and SCRIPTS execution engine.
- **NCR 53C9x / AM53C974 ESP (`hba.lisp`)**: 8-bit register file (`TCL`, `TCM`, `FIFO`, `CMD`, `RSTAT/WBUSID`, `RINTR/WSEL`, `RSEQ/WSYNTP`, `RFLAGS/WSYNO`, `CFG1..4`, `TCH`, `RSTAT2`) and command state machine.

## Specifications

- T10 SCSI Primary Commands - 3/4 (`[SPC3]`, `[SPC4]`) and SCSI Block Commands - 3 (`[SBC3]`).
- LSI Logic SYM53C895A PCI-Ultra2 SCSI I/O Processor Technical Manual (`[LSI895A]`).
- NCR 53C90A/53C90B/53C94/53C95/53C96 Advanced SCSI Controller Data Manual (`[NCR53C9X]`).
