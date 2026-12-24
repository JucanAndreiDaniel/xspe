;;;; svc.lisp - INT 21h's functions, each declared once: served (int.lisp) or refused with the reason.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc-decl NUMBER lisp-name "Name" :args (register ...) :refused "why")
;;;;
;;;; A number is the interrupt's vector in bits 8 up and AH below. The names and numbers are Microsoft's
;;;; [MSDOS] v4.0/src/INC/SYSCALL.INC. A register is :al, :dl, :bx, ... or (segment offset).

(in-package :os.dos)

(os:define-svc-table)

(defsvc-decl #x2100 dos-terminate "Abort")
(defsvc-decl #x2101 dos-char-in "Std_Con_Input")
(defsvc-decl #x2102 dos-char-out "Std_Con_Output" :args (:dl))
(defsvc-decl #x2103 dos-aux-in "Std_Aux_Input"
  :refused "no auxiliary or printer device is described")
(defsvc-decl #x2104 dos-aux-out "Std_Aux_Output"
  :refused "no auxiliary or printer device is described")
(defsvc-decl #x2105 dos-printer-out "Std_Printer_Output"
  :refused "no auxiliary or printer device is described")
(defsvc-decl #x2106 dos-raw-io "Raw_Con_IO" :args (:dl))
(defsvc-decl #x2107 dos-raw-in "Raw_Con_Input")
(defsvc-decl #x2108 dos-char-in-noecho "Std_Con_Input_No_Echo")
(defsvc-decl #x2109 dos-puts "Std_Con_String_Output" :args ((:ds :dx)))
(defsvc-decl #x210A dos-gets "Std_Con_String_Input" :args ((:ds :dx)))
(defsvc-decl #x210B dos-in-status "Std_Con_Input_Status")
(defsvc-decl #x210C dos-in-flush "Std_Con_Input_Flush" :args (:al))
(defsvc-decl #x210D dos-disk-reset "Disk_Reset")
(defsvc-decl #x210E dos-set-drive "Set_Default_Drive" :args (:dl))
(defsvc-decl #x210F dos-fcb-open "FCB_Open" :args ((:ds :dx)))
(defsvc-decl #x2110 dos-fcb-close "FCB_Close" :args ((:ds :dx)))
(defsvc-decl #x2111 dos-fcb-find-first "Dir_Search_First"
  :refused "no FCB directory search: the file hooks list no directory")
(defsvc-decl #x2112 dos-fcb-find-next "Dir_Search_Next"
  :refused "no FCB directory search: the file hooks list no directory")
(defsvc-decl #x2113 dos-fcb-delete "FCB_Delete" :args ((:ds :dx)))
(defsvc-decl #x2114 dos-fcb-seq-read "FCB_Seq_Read" :args ((:ds :dx)))
(defsvc-decl #x2115 dos-fcb-seq-write "FCB_Seq_Write" :args ((:ds :dx)))
(defsvc-decl #x2116 dos-fcb-create "FCB_Create" :args ((:ds :dx)))
(defsvc-decl #x2117 dos-fcb-rename "FCB_Rename"
  :refused "no FCB directory search: the file hooks list no directory")
(defsvc-decl #x2119 dos-get-drive "Get_Default_Drive")
(defsvc-decl #x211A dos-set-dta "Set_DMA" :args ((:ds :dx)))
(defsvc-decl #x211F dos-default-dpb "Get_Default_DPB"
  :refused "no drive parameter block or free space is described")
(defsvc-decl #x2121 dos-fcb-random-read "FCB_Random_Read" :args ((:ds :dx)))
(defsvc-decl #x2122 dos-fcb-random-write "FCB_Random_Write" :args ((:ds :dx)))
(defsvc-decl #x2123 dos-fcb-size "Get_FCB_File_Length" :args ((:ds :dx)))
(defsvc-decl #x2124 dos-fcb-position "Get_FCB_Position" :args ((:ds :dx)))
(defsvc-decl #x2125 dos-set-vector "Set_Interrupt_Vector" :args (:al (:ds :dx)))
(defsvc-decl #x2126 dos-create-psp "Create_Process_Data_Block"
  :refused "an undocumented or internal structure is not described")
(defsvc-decl #x2127 dos-fcb-block-read "FCB_Random_Read_Block" :args ((:ds :dx) :cx))
(defsvc-decl #x2128 dos-fcb-block-write "FCB_Random_Write_Block" :args ((:ds :dx) :cx))
(defsvc-decl #x2129 dos-parse-name "Parse_File_Descriptor" :args (:al (:ds :si) (:es :di)))
(defsvc-decl #x212A dos-get-date "Get_Date")
(defsvc-decl #x212B dos-set-date "Set_Date"
  :refused "the clock is the board's and is not set")
(defsvc-decl #x212C dos-get-time "Get_Time")
(defsvc-decl #x212D dos-set-time "Set_Time"
  :refused "the clock is the board's and is not set")
(defsvc-decl #x212E dos-set-verify "Set_Verify_On_Write" :args (:al))
(defsvc-decl #x212F dos-get-dta "Get_DMA")
(defsvc-decl #x2130 dos-get-version "Get_Version")
(defsvc-decl #x2131 dos-keep "Keep_Process" :args (:al :dx))
(defsvc-decl #x2132 dos-get-dpb "Get_DPB"
  :refused "no drive parameter block or free space is described")
(defsvc-decl #x2133 dos-break-flag "Set_CTRL_C_Trapping" :args (:al :dl))
(defsvc-decl #x2134 dos-indos "Get_InDOS_Flag"
  :refused "an undocumented or internal structure is not described")
(defsvc-decl #x2135 dos-get-vector "Get_Interrupt_Vector" :args (:al))
(defsvc-decl #x2136 dos-free-space "Get_Drive_Freespace"
  :refused "no drive parameter block or free space is described")
(defsvc-decl #x2137 dos-switch-char "Char_Oper"
  :refused "an undocumented or internal structure is not described")
(defsvc-decl #x2138 dos-country "International"
  :refused "no country or code page information is described")
(defsvc-decl #x2139 dos-mkdir "MKDir" :args ((:ds :dx)))
(defsvc-decl #x213A dos-rmdir "RMDir"
  :refused "one directory: the file hooks list and enter none")
(defsvc-decl #x213B dos-chdir "CHDir"
  :refused "one directory: the file hooks list and enter none")
(defsvc-decl #x213C dos-create "Creat" :args ((:ds :dx) :cx))
(defsvc-decl #x213D dos-open "Open" :args (:al (:ds :dx)))
(defsvc-decl #x213E dos-close "Close" :args (:bx))
(defsvc-decl #x213F dos-read "Read" :args (:bx :cx (:ds :dx)))
(defsvc-decl #x2140 dos-write "Write" :args (:bx :cx (:ds :dx)))
(defsvc-decl #x2141 dos-unlink "Unlink" :args ((:ds :dx)))
(defsvc-decl #x2142 dos-seek "LSeek" :args (:al :bx :cx :dx))
(defsvc-decl #x2143 dos-attributes "CHMod"
  :refused "the file hooks give no attributes")
(defsvc-decl #x2144 dos-ioctl "IOCtl" :args (:al :bx))
(defsvc-decl #x2145 dos-dup "XDup" :args (:bx))
(defsvc-decl #x2146 dos-dup2 "XDup2" :args (:bx :cx))
(defsvc-decl #x2147 dos-get-dir "Current_Dir" :args (:dl (:ds :si)))
(defsvc-decl #x2148 dos-alloc "Alloc" :args (:bx))
(defsvc-decl #x2149 dos-free "Dealloc" :args (:es))
(defsvc-decl #x214A dos-resize "Setblock" :args (:es :bx))
(defsvc-decl #x214B dos-exec "Exec" :args (:al (:ds :dx) (:es :bx)))
(defsvc-decl #x214C dos-exit "Exit" :args (:al))
(defsvc-decl #x214D dos-wait "WaitProcess")
(defsvc-decl #x214E dos-find-first "Find_First"
  :refused "no directory search: the file hooks list no directory")
(defsvc-decl #x214F dos-find-next "Find_Next"
  :refused "no directory search: the file hooks list no directory")
(defsvc-decl #x2150 dos-set-psp "Set_Current_PDB" :args (:bx))
(defsvc-decl #x2151 dos-get-psp "Get_Current_PDB")
(defsvc-decl #x2152 dos-list-of-lists "Get_In_Vars"
  :refused "an undocumented or internal structure is not described")
(defsvc-decl #x2153 dos-set-dpb "SetDPB"
  :refused "an undocumented or internal structure is not described")
(defsvc-decl #x2154 dos-get-verify "Get_Verify_On_Write")
(defsvc-decl #x2155 dos-dup-psp "Dup_PDB"
  :refused "an undocumented or internal structure is not described")
(defsvc-decl #x2156 dos-rename "Rename" :args ((:ds :dx) (:es :di)))
(defsvc-decl #x2157 dos-file-times "File_Times"
  :refused "the file hooks give no times")
(defsvc-decl #x2158 dos-alloc-strategy "AllocOper" :args (:al :bx))
(defsvc-decl #x2159 dos-extended-error "GetExtendedError"
  :refused "the class, action and locus table is not described")
(defsvc-decl #x215A dos-create-temp "CreateTempFile"
  :refused "the name it makes is not described")
(defsvc-decl #x215B dos-create-new "CreateNewFile" :args ((:ds :dx) :cx))
(defsvc-decl #x215C dos-lock "LockOper"
  :refused "no network or sharing is described")
(defsvc-decl #x215D dos-server "ServerCall"
  :refused "no network or sharing is described")
(defsvc-decl #x215E dos-user "UserOper"
  :refused "no network or sharing is described")
(defsvc-decl #x215F dos-assign "AssignOper"
  :refused "no network or sharing is described")
(defsvc-decl #x2160 dos-name-trans "xNameTrans"
  :refused "an undocumented or internal structure is not described")
(defsvc-decl #x2162 dos-current-psp "GetCurrentPSP")
(defsvc-decl #x2163 dos-dbcs "ECS_CALL"
  :refused "no country or code page information is described")
(defsvc-decl #x2164 dos-printer-flag "Set_Printer_Flag"
  :refused "an undocumented or internal structure is not described")
(defsvc-decl #x2165 dos-ext-country "GetExtCntry"
  :refused "no country or code page information is described")
(defsvc-decl #x2166 dos-code-page "GetSetCdPg"
  :refused "no country or code page information is described")
(defsvc-decl #x2167 dos-handle-count "ExtHandle"
  :refused "a longer handle table is not described")
(defsvc-decl #x2168 dos-commit "Commit" :args (:bx))
(defsvc-decl #x2169 dos-media-id "GetSetMediaID"
  :refused "no drive parameter block or free space is described")
(defsvc-decl #x216B dos-ifs-ioctl "IFS_IOCTL"
  :refused "no network or sharing is described")
(defsvc-decl #x216C dos-extended-open "ExtOpen"
  :refused "the extended open's actions are not described")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun int21-number (name)
    "the number (2100h + AH) of the INT 21h function that Microsoft names NAME"
    (let ((d (svc-decl-by-name name)))
      (unless d (error "os.dos: INT 21h has no function ~A" name))
      (first d))))
