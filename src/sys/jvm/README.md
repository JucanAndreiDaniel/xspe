# src/sys/jvm - the Java Virtual Machine as a machine

Package `SYS.JVM` (uses `CL`, `CORE`, `LIB` and `ISA.JVM`). The instructions of `src/isa/jvm` stop at what they
leave to the virtual machine around them: a constant pool entry that is not resolved (`:unresolved`) and a native
method (`:native`). This area takes these stops. `-DXSPE_MACHINE=jvm` makes a binary of it (docs/run.md, "The
JVM").

| File | Contents |
|---|---|
| `link.lisp` | One class file, read by `src/lib/jclass.lisp`, loaded and linked ([JVMS21] 5.3, 5.4): its run-time constant pool, fields, methods, exception tables and vtable; the classes of the primitive arrays; the first frame of `main`. The hooks of the HLE. |
| `rt.lisp` | Resolution of `Class`, `String`, `Fieldref`, `Methodref` and `InterfaceMethodref` entries ([JVMS21] 5.4.3). The call of a native. The run: `rt-slice`, `rt-run`, `rt-report`. |
| `main.lisp` | The machine in the binary: the class file read through the platform's host files, the run interface's hooks (`src/run/machine.lisp`). |
| `hle/javase.lisp` | The HLE of the class library: `Object`, `String`, `System`, `PrintStream` and the Throwables that the virtual machine throws, as records with no Java code; the natives `Object.<init>` and `PrintStream.println`. |

## HLE and LLE

The class library is the HLE area `hle/` (`XSPE_MACHINE_HLE_AREAS`). The loader, the instructions and the run loop
do not depend on it: they call its hooks in `link.lisp`, which do nothing without it. In `lle` mode the class loads,
and its first reference to the library stops the run (`no such class java/lang/Object`). The test `jvm_prog_lle`
shows this. To run the library "raw" needs more than one class file (a gap below).

## Use

```lisp
(put-table +rt-cf+ bytes 0 size)                ; the class file in guest memory
(when (and (= (rt-load size 65) 1) (= (rt-start cpu) 1))
  (rt-run :se21 cpu budget))
(rt-report cpu)                                  ; an uncaught exception, or why it stopped
```

The second argument of `rt-load` is the newest major version of the model ([JVMS21] 4.1). A class file of a newer
version stops with `class file version`.

## Stops

When the runtime cannot do a thing, it stops with a named reason (`+RT-...+` in `link.lisp`) and an argument. It
does not guess.

## Gaps

- One class file only. A superclass must be a class of the HLE. No interfaces of its own.
- The static initializer (`<clinit>`, [JVMS21] 5.5) is not run: a class that has one stops.
- No array class by name (`[I` in a `Class` entry), no `java.lang.Class` objects (`ldc` of a class).
- `MethodHandle`, `MethodType`, `Dynamic` and `InvokeDynamic` entries are not resolved.
- The bytes of a string's modified UTF-8 are taken as Latin-1.
- A Throwable keeps no message and no stack trace. The constructor of an exception that the virtual machine throws
  is not run (the maintainer chose this).
- The catch types of an exception table are resolved when the class is linked, not when an exception is thrown (the
  maintainer chose this).
- No collector. A full heap stops the run (`no room`); the instruction refuses with `+refuse-no-heap+` (the
  maintainer chose this).
- The selection of `invokespecial` (`ACC_SUPER`) is the runtime's at resolution (the maintainer chose this).
- One thread.

## The command line

`kit [options] IMAGE`. The options and settings of every machine, what the
command line refuses and what a run says first are in
[docs/run.md](../../../docs/run.md#options-of-every-machine). This page has
the machine's own.

<!-- modes -->
Modes: `hle`, `lle` (the first is the default; `-DXSPE_MODE`).

The machine declares no option of its own.
