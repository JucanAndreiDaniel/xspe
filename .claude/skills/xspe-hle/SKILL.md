---
name: xspe-hle
description: "Add or fix an HLE function of a system in xspe. Examples are an LV2 syscall, a library function, a PS1 BIOS call, a PS2 kernel call and a Horizon SVC. Use it when a run logs a TODO or unknown call. Use it also when a game waits on a system call."
---

# HLE for a system

A machine's HLE is a layer that you can detach (`docs/design.md`, "HLE and LLE"). The loader, the CPU, the memory
map and the GPU call only its hooks. A body models only what the guest can see, and it returns what the console
returns, also for bad arguments.

## Where each system is

| System | Area | Define a function with | State and tests |
| --- | --- | --- | --- |
| PS3 LV2 and libraries | `src/sys/ps3/lv2/` (`SYS.PS3.LV2`) | `defhle "module" "name"`, `deflv2 NUMBER "name"`, `defhle-todo`, `deflv2-todo` (`abi.lisp`) | `lv2/README.md`, `tests/sys/ps3/lv2/`, the `ps3-kernel` skill |
| PS4 and PS5 (Orbis) | `src/os/orbis/hle/` (`OS.ORBIS`), `src/sys/ps4/hle/`, `src/sys/ps5/hle/` | `defhle "lib" "name"`, `defhle-fp`, `defhle-todo` (`hle.lisp`), the NID dispatch `define-orbis-dispatch` | `src/os/orbis/README.md`, `tests/sys/ps4/`, `tests/sys/ps5/` |
| PS1 BIOS | `src/os/ps1/bios/` (`calls.lisp`: the A, B and C tables) | a branch of the table, `unknown-call` for the rest | `src/os/ps1/README.md`, `tests/sys/ps1/` |
| PS2 EE kernel and IOP | `src/os/ps2/ee/kern.lisp`, `iop/iop.lisp`, `ee/sys.lisp` | the syscall table, the SIF RPC servers | `src/os/ps2/README.md`, `tests/sys/ps2/` |
| Horizon (the Switch) | `src/os/horizon/` (`OS.HORIZON`, `OS.HORIZON.KERNEL`, `OS.HORIZON.IPC`, `OS.HORIZON.SERVICE`) | `defsvc` on the SVC table from `hos.svc`, and `defipc-command` with each IPC command's prototype and body (`ipc/iface.lisp`) | `src/os/horizon/README.md`, `ipc/README.md`, `service/README.md`, the `xspe-port-scarletnx` skill |

Read the README of the area first. Its coverage list tells what works and what is a TODO.

## Procedure

1. Find the call. Run the game with the log of each call. Read the count of TODO and unknown calls in the summary:

   ```sh
   build/kit.ps3.cell.hle --headless --deterministic --log 2 --frames 300 IMAGE 2>&1 | grep -n 'hle: \(TODO\|unknown\)' | head
   build/kit.ps3.cell.hle --no-gpu --deterministic --profile --frames 300 IMAGE 2>&1 | tail -40
   ```

   Do not print the whole log. `--profile` gives the calls of each HLE function and the guest addresses where the
   threads spin.
2. Learn the behavior. Use these sources in this order:
   - the specification or the SDK documentation, if one is public.
   - a community wiki ([PSDEVWIKI], [PSXSPX], [SWITCHBREW]).
   - a reference project read for facts (`facts-scout`): the checks, the error codes, the layouts, the order of
     callbacks.
   - the guest code that calls the function, read with the assembler of the ISA.
3. Write the body in your own words in the static subset. Use guest structs (`define-guest-struct` of `src/lib`)
   for layouts. Return the error code of the console for each bad argument.
4. Write a check for each path of the body, also each error path, in the tests of the area.
5. Run the tests of the area. Then run the game again, and compare the summary with the run before the change.

## Rules

- **Facts only from GPL-2.0-only code.** RPCS3 and AnyPS5 are GPL-2.0-only. shadPS4 is a facts reference by the
  choice of the project. Read them to learn a behavior. Never translate their code. Cite the file and the commit
  in a comment, with the key of `docs/refs.md`.
- **Mark a fact from memory *(unverified)*.** Confirm a struct layout or an error code before a body depends on it.
- **Say what the kit cannot do.** A function with no body logs one line and returns the default result of the HLE.
  The summary counts it (`todo calls`, `unknown calls`, `*bios-unknown*`). Do not return success in silence for a
  call that has an effect. Refuse it, count it or name it, and say it one time (PRs #48, #53).
- **No host state in the description.** The host is reachable only through a `defhost`, with a deterministic Lisp
  reference. Time comes from the virtual clock, so that `--deterministic` gives the same run each time.
- **Block through the scheduler.** A call that must wait blocks its thread (`sched-block` and `sched-wake` on the
  PS3, `thread-block` and `thread-wake` on Orbis), and returns. Do not loop or sleep in a body.
- **A guest callback is a tail call.** The HLE cannot call guest code and wait. It tail-calls the callback with its
  own thunk as the return address, and goes on at the next stage (`hle-tail-call` on the PS3).
- **No HLE in the machine.** The loader, the CPU, the memory map and the GPU must work without the HLE area. Put a
  new hook behind the HLE, and give it a default that does nothing.
- **Large libraries behind a `defhost`.** A codec (FFmpeg) stays behind a host interface. A small exact decoder
  (PNG, inflate) stays in Lisp, in `src/lib`. Ask the maintainer before you add a dependency (PR #52).
- **Nothing of the game in a test.** A test makes its own program and its own files. A golden file holds only
  hashes, counts and the names of the functions called.

## Checks before a pull request

- Each new body has a check for its result and its error paths.
- The module name of a PS3 function is the library name of the import stub, not the PRX file name. A wrong name
  never binds.
- The summary of a game run: `todo calls` and `unknown calls` went down, and no new fault or deadlock showed. Give
  the numbers before and after in the PR body.
- The README of the area lists the new function in its coverage.
