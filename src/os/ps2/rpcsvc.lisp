;;;; rpcsvc.lisp - the functions of the IOP's RPC servers that the EE calls through the SIF, declared once.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc-decl NUMBER lisp-name "server::Name")
;;;;
;;;; NUMBER is the server's id in the upper 32 bits and the function's number (sceSifCallRpc's) in the lower 16.
;;;; FILEIO's and LOADFILE's names are [PS2SDK] fileio-common.h's and loadfile-common.h's; FILEIO's
;;;; initialisation (#xFF) and the IOP heap's numbers are as [PLAY] answers them. The arguments are each call's
;;;; own structure in the send buffer, which the bodies read (os/ps2/iop/iop.lisp): not declared yet. CDVDFSV,
;;;; MCSERV and PADMAN's functions are not declared yet either.

(in-package :os.ps2.rpc)

(os:define-svc-table)

(defsvc-decl #x800000010000 fio-f-open "fileio::FIO_F_OPEN")
(defsvc-decl #x800000010001 fio-f-close "fileio::FIO_F_CLOSE")
(defsvc-decl #x800000010002 fio-f-read "fileio::FIO_F_READ")
(defsvc-decl #x800000010003 fio-f-write "fileio::FIO_F_WRITE")
(defsvc-decl #x800000010004 fio-f-lseek "fileio::FIO_F_LSEEK")
(defsvc-decl #x800000010005 fio-f-ioctl "fileio::FIO_F_IOCTL")
(defsvc-decl #x800000010006 fio-f-remove "fileio::FIO_F_REMOVE")
(defsvc-decl #x800000010007 fio-f-mkdir "fileio::FIO_F_MKDIR")
(defsvc-decl #x800000010008 fio-f-rmdir "fileio::FIO_F_RMDIR")
(defsvc-decl #x800000010009 fio-f-dopen "fileio::FIO_F_DOPEN")
(defsvc-decl #x80000001000A fio-f-dclose "fileio::FIO_F_DCLOSE")
(defsvc-decl #x80000001000B fio-f-dread "fileio::FIO_F_DREAD")
(defsvc-decl #x80000001000C fio-f-getstat "fileio::FIO_F_GETSTAT")
(defsvc-decl #x80000001000D fio-f-chstat "fileio::FIO_F_CHSTAT")
(defsvc-decl #x80000001000E fio-f-format "fileio::FIO_F_FORMAT")
(defsvc-decl #x80000001000F fio-f-adddrv "fileio::FIO_F_ADDDRV")
(defsvc-decl #x800000010010 fio-f-deldrv "fileio::FIO_F_DELDRV")
(defsvc-decl #x8000000100FF fio-init "fileio::init")
(defsvc-decl #x800000030001 heap-alloc "heap::alloc")
(defsvc-decl #x800000030002 heap-free "heap::free")
(defsvc-decl #x800000030004 heap-allocsysmemory "heap::AllocSysMemory")
(defsvc-decl #x800000030005 heap-querymemsize "heap::QueryMemSize")
(defsvc-decl #x800000030006 heap-querymaxfreememsize "heap::QueryMaxFreeMemSize")
(defsvc-decl #x800000030007 heap-querytotalfreememsize "heap::QueryTotalFreeMemSize")
(defsvc-decl #x800000060000 lf-f-mod-load "loadfile::LF_F_MOD_LOAD")
(defsvc-decl #x800000060001 lf-f-elf-load "loadfile::LF_F_ELF_LOAD")
(defsvc-decl #x800000060002 lf-f-set-addr "loadfile::LF_F_SET_ADDR")
(defsvc-decl #x800000060003 lf-f-get-addr "loadfile::LF_F_GET_ADDR")
(defsvc-decl #x800000060004 lf-f-mg-mod-load "loadfile::LF_F_MG_MOD_LOAD")
(defsvc-decl #x800000060005 lf-f-mg-elf-load "loadfile::LF_F_MG_ELF_LOAD")
(defsvc-decl #x800000060006 lf-f-mod-buf-load "loadfile::LF_F_MOD_BUF_LOAD")
(defsvc-decl #x800000060007 lf-f-mod-stop "loadfile::LF_F_MOD_STOP")
(defsvc-decl #x800000060008 lf-f-mod-unload "loadfile::LF_F_MOD_UNLOAD")
(defsvc-decl #x800000060009 lf-f-search-mod-by-name "loadfile::LF_F_SEARCH_MOD_BY_NAME")
(defsvc-decl #x80000006000A lf-f-search-mod-by-address "loadfile::LF_F_SEARCH_MOD_BY_ADDRESS")
(defsvc-decl #x8000000600FF lf-f-get-version "loadfile::LF_F_GET_VERSION")
