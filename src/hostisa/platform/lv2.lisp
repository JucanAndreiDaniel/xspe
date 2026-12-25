;;;; lv2.lisp - the LV2 host (XSPE_PLATFORM=lv2, Cell PPE): its PPU threads, waits and fixed 1c x 2-SMT topology.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md, [CBEHB], [CBEARCH]. Cell's PPE is 1 physical dual-issue in-order PowerPC64 core with
;;;; 2-way SMT at 3.2 GHz, 512 KiB L2 cache and no L3 cache (:cores 1 :smt 2 :l3-kib 0, matching cputopo.lisp's
;;;; physical-core contract; SPUs live in CORE:PASSPLAN :cell). LV2 exposes no user thread-affinity pinning.
;;;; While LV2 builds compile with CTIL_ONE_THREAD (cmake/lv2plat.cmake), 1 physical core keeps CORE:CONCPLAN
;;;; honestly in cooperative :fiber mode on PPU; when multi-threaded LV2 builds drop CTIL_ONE_THREAD and
;;;; platprobe measures real console latencies, the *(unverified)* estimates below will be replaced in place.

(in-package :isel)

(defhostisa lv2
  :row ("XSPE_PLATFORM" "lv2")
  :clusters ((0 :kind "cell-ppe" :cpus (0 1) :cores 1 :smt 2 :clock-mhz 3200 :l3-kib 0 :capacity 1024))
  :affinity nil)

(defhostcmd lv2 helper-handoff
  :kind :issue :cost (:cpu 1000000000))        ; CTIL_ONE_THREAD on LV2; estimated sys_cond_signal ~18000 ns / p99 45000 ns *(unverified)* once multi-threaded

(defhostcmd lv2 mux-wait
  :kind :wait :on :kernel
  :late 50000 :p99 120000)                     ; sys_event_queue_receive / sys_timer_usleep lateness *(unverified)*

(defhostcmd lv2 kernel-wait
  :kind :wait :on :kernel
  :cost (:cpu 6000))                           ; sys_cond_wait sleep/wake CPU cost on waiting PPU thread *(unverified)*
