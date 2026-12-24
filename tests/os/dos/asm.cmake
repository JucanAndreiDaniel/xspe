# SPDX-License-Identifier: GPL-3.0-or-later
# The test programs of os_dos: each NAME.S of this folder assembled and linked as a flat image (a .COM at 100h, an
# .EXE at 0 with the header it writes itself), and all of them written to OUT as Lisp arrays *NAME*.
# cmake -DCC=<clang> -DLLD=<ld.lld> -DINC=<folder of dosfn.inc> -DSRC=<this folder> -DOUT=<file.lisp> -P asm.cmake
cmake_minimum_required(VERSION 3.28)
get_filename_component(dir ${OUT} DIRECTORY)
set(lisp ";;;; written by tests/os/dos/asm.cmake\n(in-package :os.dos.test)\n")
foreach(p main:0x100 child:0 tsr:0x100 cpm:0x100 dir:0x100)
    string(REPLACE ":" ";" p ${p})
    list(GET p 0 name)
    list(GET p 1 at)
    execute_process(COMMAND ${CC} --target=i386-none-elf -c -I${INC} -I${SRC} ${SRC}/${name}.S -o ${dir}/${name}.o
        COMMAND_ERROR_IS_FATAL ANY)
    execute_process(COMMAND ${LLD} -m elf_i386 -e 0 --image-base=0 -Ttext=${at} --oformat=binary ${dir}/${name}.o -o ${dir}/${name}.bin
        COMMAND_ERROR_IS_FATAL ANY)
    file(READ ${dir}/${name}.bin hex HEX)
    string(LENGTH "${hex}" n)
    math(EXPR n "${n} / 2")
    string(REGEX REPLACE "([0-9a-f][0-9a-f])" " #x\\1" bytes "${hex}")
    string(APPEND lisp "(declaim (type (simple-array u8 (${n})) *${name}*))\n"
        "(defparameter *${name}* (make-array ${n} :element-type 'u8 :initial-contents '(${bytes})))\n")
endforeach()
file(WRITE ${OUT} "${lisp}")
