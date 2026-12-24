;;;; cstdio.lisp - <cstdio>: the C streams; all of them are the system's or wait for libc.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cstdio" (:clause "[cstdio.syn]" :uses ("cstdio" "cstdarg"))
  (:namespace "std"
    (:class "FILE" (:clause "[cstdio.syn]" :refused "system: a stream of the system"))
    (:class "fpos_t" (:clause "[cstdio.syn]" :refused "system: a stream's position"))
    (:variable "_IOFBF" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "_IOLBF" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "_IONBF" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "BUFSIZ" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "EOF" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "FOPEN_MAX" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "FILENAME_MAX" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "L_tmpnam" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "SEEK_CUR" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "SEEK_END" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "SEEK_SET" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "TMP_MAX" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "stderr" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "stdin" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:variable "stdout" :int (:clause "[cstdio.syn]" :refused "form: a macro"))
    (:function "remove" ((filename (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no remove"))
    (:function "rename" ((from (:ptr (:const :char))) (to (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no rename"))
    (:function "tmpfile" () (:ptr "FILE")
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no tmpfile"))
    (:function "tmpnam" ((s (:ptr :char))) (:ptr :char)
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no tmpnam"))
    (:function "fclose" ((stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fclose"))
    (:function "fflush" ((stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fflush"))
    (:function "fopen" ((filename (:ptr (:const :char))) (mode (:ptr (:const :char)))) (:ptr "FILE")
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fopen"))
    (:function "freopen" ((filename (:ptr (:const :char))) (mode (:ptr (:const :char))) (stream (:ptr "FILE")))
             (:ptr "FILE")
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no freopen"))
    (:function "setbuf" ((stream (:ptr "FILE")) (buf (:ptr :char))) :void
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no setbuf"))
    (:function "setvbuf" ((stream (:ptr "FILE")) (buf (:ptr :char)) (mode :int) (size :size)) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no setvbuf"))
    (:function "fgetc" ((stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fgetc"))
    (:function "fgets" ((s (:ptr :char)) (n :int) (stream (:ptr "FILE"))) (:ptr :char)
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fgets"))
    (:function "fputc" ((ch :int) (stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fputc"))
    (:function "fputs" ((s (:ptr (:const :char))) (stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fputs"))
    (:function "getc" ((stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no getc"))
    (:function "getchar" () :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no getchar"))
    (:function "putc" ((ch :int) (stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no putc"))
    (:function "putchar" ((ch :int)) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no putchar"))
    (:function "puts" ((s (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no puts"))
    (:function "ungetc" ((ch :int) (stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no ungetc"))
    (:function "fread" ((ptr (:ptr :void)) (size :size) (n :size) (stream (:ptr "FILE"))) :size
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fread"))
    (:function "fwrite" ((ptr (:ptr (:const :void))) (size :size) (n :size) (stream (:ptr "FILE"))) :size
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fwrite"))
    (:function "fgetpos" ((stream (:ptr "FILE")) (pos (:ptr "fpos_t"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fgetpos"))
    (:function "fseek" ((stream (:ptr "FILE")) (offset :long) (whence :int)) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fseek"))
    (:function "fsetpos" ((stream (:ptr "FILE")) (pos (:ptr (:const "fpos_t")))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no fsetpos"))
    (:function "ftell" ((stream (:ptr "FILE"))) :long
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no ftell"))
    (:function "rewind" ((stream (:ptr "FILE"))) :void
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no rewind"))
    (:function "clearerr" ((stream (:ptr "FILE"))) :void
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no clearerr"))
    (:function "feof" ((stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no feof"))
    (:function "ferror" ((stream (:ptr "FILE"))) :int
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no ferror"))
    (:function "perror" ((s (:ptr (:const :char)))) :void
      (:clause "[cstdio.syn]" :refused "system: a stream or a file of the system, and libc declares no perror"))
    (:function "fprintf" ((stream (:ptr "FILE")) (format (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]"
               :refused "form: the ellipsis cannot be said; libc declares none of the formatted functions"))
    (:function "fscanf" ((stream (:ptr "FILE")) (format (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]"
               :refused "form: the ellipsis cannot be said; libc declares none of the formatted functions"))
    (:function "printf" ((format (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]"
               :refused "form: the ellipsis cannot be said; libc declares none of the formatted functions"))
    (:function "scanf" ((format (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]"
               :refused "form: the ellipsis cannot be said; libc declares none of the formatted functions"))
    (:function "snprintf" ((s (:ptr :char)) (n :size) (format (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]"
               :refused "form: the ellipsis cannot be said; libc declares none of the formatted functions"))
    (:function "sprintf" ((s (:ptr :char)) (format (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]"
               :refused "form: the ellipsis cannot be said; libc declares none of the formatted functions"))
    (:function "sscanf" ((s (:ptr (:const :char))) (format (:ptr (:const :char)))) :int
      (:clause "[cstdio.syn]"
               :refused "form: the ellipsis cannot be said; libc declares none of the formatted functions"))
    (:function "vfprintf" ((stream (:ptr "FILE")) (format (:ptr (:const :char))) (arg "va_list")) :int
      (:clause "[cstdio.syn]" :refused "libc: libc declares no vfprintf"))
    (:function "vfscanf" ((stream (:ptr "FILE")) (format (:ptr (:const :char))) (arg "va_list")) :int
      (:clause "[cstdio.syn]" :refused "libc: libc declares no vfscanf"))
    (:function "vprintf" ((format (:ptr (:const :char))) (arg "va_list")) :int
      (:clause "[cstdio.syn]" :refused "libc: libc declares no vprintf"))
    (:function "vscanf" ((format (:ptr (:const :char))) (arg "va_list")) :int
      (:clause "[cstdio.syn]" :refused "libc: libc declares no vscanf"))
    (:function "vsnprintf" ((s (:ptr :char)) (n :size) (format (:ptr (:const :char))) (arg "va_list")) :int
      (:clause "[cstdio.syn]" :refused "libc: libc declares no vsnprintf"))
    (:function "vsprintf" ((s (:ptr :char)) (format (:ptr (:const :char))) (arg "va_list")) :int
      (:clause "[cstdio.syn]" :refused "libc: libc declares no vsprintf"))
    (:function "vsscanf" ((s (:ptr (:const :char))) (format (:ptr (:const :char))) (arg "va_list")) :int
      (:clause "[cstdio.syn]" :refused "libc: libc declares no vsscanf"))))
