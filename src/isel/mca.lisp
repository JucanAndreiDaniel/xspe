;;;; mca.lisp - microarchitectural block and DAG cost simulator (port of ucas src/x86mca.c).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; ISA-neutral interface to ctil's C engine (tools/ctil/src/mca.c: %MCA-RUN,
;;;; %MCA-DAG-COST), with an exact Common Lisp reference for ECL (#-ctil) and
;;;; differential checking.
;;;;
;;;; An instruction descriptor is a list (or vector) of 7, 10 or 11 elements:
;;;;   (lat rtp uops ports d0 d1 d2 [c0 c1 c2 [nop]])
;;;; where LAT and RTP are latency and reciprocal throughput in cycles, UOPS
;;;; fused-domain uops, PORTS the execution-port bitmask, D0..D2 producer
;;;; indices (-1 for none), C0..C2 carried-dependency flags (0/1 or nil/t),
;;;; and NOP marks a zero-uop placeholder (ucas's XC_NONE).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(mca-ports-mask mca-lisp-run mca-lisp-dag-cost mca-run mca-dag-cost mca-cost-units))

  (defconstant +mca-maxport+ 12)
  (defconstant +mca-liters+ 160)
  (defconstant +mca-lfrom+ 40)
  (defconstant +mca-huge+ 1.0d300)

  (defun mca-ports-mask (ports-str port-names)
    "bitmask of the space-separated port names in PORTS-STR against PORT-NAMES
     (a list of strings, index -> bit). Returns nil if PORTS-STR is nil/empty
     or names a port not in PORT-NAMES."
    (when (and (stringp ports-str) (> (length ports-str) 0) port-names)
      (let ((mask 0) (len (length ports-str)) (i 0) (any nil))
        (loop while (< i len) do
          (loop while (and (< i len) (char= (char ports-str i) #\Space)) do (incf i))
          (when (< i len)
            (let ((start i))
              (loop while (and (< i len) (not (char= (char ports-str i) #\Space))) do (incf i))
              (let* ((tok (subseq ports-str start i))
                     (pos (position tok port-names :test #'string=)))
                (unless (and pos (< pos +mca-maxport+))
                  (return-from mca-ports-mask nil))
                (setq mask (logior mask (ash 1 pos)) any t)))))
        (and any (> mask 0) mask))))

  ;; ---- Common Lisp reference (matches tools/ctil/src/mca.c and ucas src/x86mca.c) ----

  (defun mca-unpack-insn (entry)
    "-> (lat-f32 rtp-f32 uops ports d0 d1 d2 c0 c1 c2 nop)"
    (let* ((v (if (vectorp entry) entry (coerce entry 'vector)))
           (nf (length v)))
      (vector (float (svref v 0) 1.0)
              (float (svref v 1) 1.0)
              (svref v 2)
              (svref v 3)
              (svref v 4)
              (svref v 5)
              (svref v 6)
              (if (>= nf 10) (if (and (svref v 7) (not (eql (svref v 7) 0))) 1 0) 0)
              (if (>= nf 10) (if (and (svref v 8) (not (eql (svref v 8) 0))) 1 0) 0)
              (if (>= nf 10) (if (and (svref v 9) (not (eql (svref v 9) 0))) 1 0) 0)
              (if (= nf 11) (if (and (svref v 10) (not (eql (svref v 10) 0))) 1 0) 0))))

  (defun mca-unit-bound-p (in)
    (let ((rtp (svref in 1)) (uops (svref in 2)) (np (logcount (svref in 3))))
      (and (>= rtp 2.0)
           (> (* rtp (float np 1.0)) (* 1.5 (float uops 1.0))))))

  (defun mca-lisp-pressure (ins)
    (let ((pr (make-array +mca-maxport+ :initial-element 0.0d0))
          (n (length ins)))
      (loop for pass from 1 to +mca-maxport+ do
        (dotimes (i n)
          (let* ((c (svref ins i))
                 (ports (svref c 3))
                 (np (logcount ports)))
            (when (and (= np pass) (= (svref c 10) 0))
              (let ((left 0.0d0))
                (if (mca-unit-bound-p c)
                    (progn
                      (dotimes (p +mca-maxport+)
                        (when (logbitp p ports)
                          (incf (svref pr p) (float (svref c 1) 1.0d0))
                          (return)))
                      (setq left (float (1- (svref c 2)) 1.0d0)))
                    (let* ((rn (* (svref c 1) (float np 1.0)))
                           (uo (float (svref c 2) 1.0)))
                      (setq left (float (if (> rn uo) rn uo) 1.0d0))))
                (loop while (> left 1.0d-9) do
                  (let ((step (if (< left 0.0625d0) left 0.0625d0))
                        (best -1))
                    (dotimes (p +mca-maxport+)
                      (when (and (logbitp p ports)
                                 (or (< best 0) (< (svref pr p) (svref pr best))))
                        (setq best p)))
                    (when (< best 0) (return))
                    (incf (svref pr best) step)
                    (decf left step))))))))
      pr))

  (defun mca-lisp-latency-bound (ins loop-p)
    (let* ((n (length ins))
           (iters (if loop-p +mca-liters+ 1))
           (tm (make-array (* n iters) :initial-element 0.0d0)))
      (dotimes (it iters)
        (dotimes (i n)
          (let ((c (svref ins i)) (s 0.0d0))
            (dotimes (k 3)
              (let ((d (svref c (+ 4 k))))
                (when (>= d 0)
                  (let ((car-p (= (svref c (+ 7 k)) 1)))
                    (unless (and car-p (= it 0))
                      (let ((v (svref tm (+ (* (if car-p (1- it) it) n) d))))
                        (when (> v s) (setq s v))))))))
            (setf (svref tm (+ (* it n) i)) (+ s (float (svref c 0) 1.0d0))))))
      (if (not loop-p)
          (let ((best 0.0d0))
            (dotimes (i n best)
              (when (> (svref tm i) best) (setq best (svref tm i)))))
          (let ((a 0.0d0) (z 0.0d0))
            (dotimes (i n)
              (let ((va (svref tm (+ (* (1- +mca-lfrom+) n) i)))
                    (vz (svref tm (+ (* (1- iters) n) i))))
                (when (> va a) (setq a va))
                (when (> vz z) (setq z vz))))
            (/ (- z a) (float (- iters +mca-lfrom+) 1.0d0))))))

  (defun mca-limit-keyword (lat port fe)
    (cond ((and (>= lat port) (>= lat fe)) :latency)
          ((>= port fe) :port)
          (t :frontend)))

  (defun mca-lisp-run (width rob sched nport insns &optional loop-p)
    "Common Lisp reference for %MCA-RUN -> (cycles lat port fe uops busiest limit pressure-vec)."
    (let* ((ins (coerce (map 'list #'mca-unpack-insn insns) 'vector))
           (n (length ins)))
      (when (= n 0)
        (return-from mca-lisp-run
          (list 0.0d0 0.0d0 0.0d0 0.0d0 0.0d0 0 :latency (make-array nport :initial-element 0.0d0))))
      (let* ((iters (if loop-p +mca-liters+ 1))
             (tot (* n iters))
             (done (make-array tot :initial-element +mca-huge+))
             (left (make-array tot :initial-element 0))
             (mainleft (make-array tot :initial-element 0))
             (pfree (make-array +mca-maxport+ :initial-element 0.0d0))
             (pload (make-array +mca-maxport+ :initial-element 0.0d0))
             (ret 0) (disp 0) (first-i 0) (cyc 0.0d0)
             (fe-uops 0.0d0) (cycles 0.0d0))
        (dotimes (i tot)
          (let ((c (svref ins (mod i n))))
            (if (= (svref c 10) 1)
                (setf (svref left i) 0 (svref done i) 0.0d0)
                (setf (svref left i) (if (> (svref c 2) 0) (svref c 2) 1)
                      (svref mainleft i) (if (mca-unit-bound-p c) 1 0)))))
        (dotimes (i n)
          (let ((c (svref ins i)))
            (when (= (svref c 10) 0)
              (incf fe-uops (float (svref c 2) 1.0d0)))))
        (let ((max-cyc (+ (* (float tot 1.0d0) 400.0d0) 1000.0d0)))
          (loop while (and (< ret tot) (< cyc max-cyc)) do
            (let ((budget width) (inwin 0))
              (loop while (and (< ret disp) (<= (svref done ret) cyc)) do (incf ret))
              (loop while (and (< disp tot) (< (- disp ret) rob)) do
                (let* ((m (svref ins (mod disp n)))
                       (uo (if (= (svref m 10) 1) 0 (svref m 2))))
                  (when (and (> uo budget) (< budget width)) (return))
                  (decf budget uo)
                  (incf disp)
                  (when (<= budget 0) (return))))
              (loop while (and (< first-i disp) (= (svref left first-i) 0)) do (incf first-i))
              (loop for i from first-i below disp
                    while (< inwin sched) do
                (when (> (svref left i) 0)
                  (incf inwin)
                  (let* ((m (svref ins (mod i n)))
                         (it (floor i n))
                         (ready t))
                    (dotimes (k 3)
                      (when ready
                        (let ((d (svref m (+ 4 k))))
                          (when (>= d 0)
                            (let ((car-p (= (svref m (+ 7 k)) 1)))
                              (unless (and car-p (= it 0))
                                (let ((gi (+ (* (if car-p (1- it) it) n) d)))
                                  (when (or (>= gi disp) (> (svref done gi) cyc))
                                    (setq ready nil)))))))))
                    (when ready
                      (let* ((ports (svref m 3))
                             (np (logcount ports))
                             (ub (mca-unit-bound-p m)))
                        (loop while (> (svref left i) 0) do
                          (let ((best -1) (occ 0.0d0))
                            (dotimes (p +mca-maxport+)
                              (when (and (logbitp p ports) (<= (svref pfree p) cyc)
                                         (or (< best 0) (< (svref pload p) (svref pload best))))
                                (setq best p)))
                            (when (< best 0) (return))
                            (when (>= (svref done i) (/ +mca-huge+ 2.0d0))
                              (setf (svref done i)
                                    (+ cyc (float (if (> (svref m 0) 0.0) (svref m 0) 1.0) 1.0d0))))
                            (cond
                              ((= (svref mainleft i) 1)
                               (let ((fp -1))
                                 (dotimes (p +mca-maxport+)
                                   (when (logbitp p ports) (setq fp p) (return)))
                                 (when (or (< fp 0) (> (svref pfree fp) cyc)) (return))
                                 (setq best fp occ (float (svref m 1) 1.0d0))
                                 (setf (svref mainleft i) 0)))
                              (ub (setq occ 1.0d0))
                              (t
                               (let* ((den (if (> (svref m 2) 0) (svref m 2) 1))
                                      (o (float (/ (* (svref m 1) (float np 1.0)) (float den 1.0)) 1.0d0)))
                                 (setq occ (if (< o 1.0d0) 1.0d0 o)))))
                            (setf (svref pfree best) (+ cyc occ))
                            (incf (svref pload best) occ)
                            (decf (svref left i))))))))))
            (incf cyc 1.0d0)))
        (if loop-p
            (let ((t-from 0.0d0) (t-to 0.0d0))
              (loop for i from (* (1- +mca-lfrom+) n) below (* +mca-lfrom+ n) do
                (when (> (svref done i) t-from) (setq t-from (svref done i))))
              (loop for i from (* (1- iters) n) below tot do
                (when (> (svref done i) t-to) (setq t-to (svref done i))))
              (setq cycles (/ (- t-to t-from) (float (- iters +mca-lfrom+) 1.0d0))))
            (dotimes (i tot)
              (when (and (> (svref done i) cycles) (< (svref done i) +mca-huge+))
                (setq cycles (svref done i)))))
        (let* ((pr (mca-lisp-pressure ins))
               (busiest 0))
          (dotimes (p +mca-maxport+)
            (when (> (svref pr p) (svref pr busiest)) (setq busiest p)))
          (let* ((port-bound (svref pr busiest))
                 (fe-bound (/ fe-uops (float width 1.0d0)))
                 (lat-bound (mca-lisp-latency-bound ins loop-p))
                 (pvec (make-array nport :initial-element 0.0d0)))
            (dotimes (p nport) (setf (svref pvec p) (svref pr p)))
            (list cycles lat-bound port-bound fe-bound fe-uops busiest
                  (mca-limit-keyword lat-bound port-bound fe-bound) pvec))))))

  (defun mca-lisp-dag-cost (width rob sched nport insns)
    "Common Lisp reference for %MCA-DAG-COST -> (dag-cost lat port fe uops busiest)."
    (declare (ignore nport))
    (let* ((ins (coerce (map 'list #'mca-unpack-insn insns) 'vector))
           (n (length ins)))
      (when (= n 0)
        (return-from mca-lisp-dag-cost (list 0.0d0 0.0d0 0.0d0 0.0d0 0.0d0 0)))
      (let* ((pr (mca-lisp-pressure ins))
             (busiest 0)
             (uops 0.0d0))
        (dotimes (p +mca-maxport+)
          (when (> (svref pr p) (svref pr busiest)) (setq busiest p)))
        (dotimes (i n)
          (let ((c (svref ins i)))
            (when (= (svref c 10) 0)
              (incf uops (float (svref c 2) 1.0d0)))))
        (let* ((port-bound (svref pr busiest))
               (fe-bound (/ uops (float width 1.0d0)))
               (lat-bound (mca-lisp-latency-bound ins nil))
               (win (float (min sched rob) 1.0d0))
               (ov (if (> uops 0.0d0) (max 1.0d0 (/ win uops)) 1.0d0))
               (c (max port-bound fe-bound (/ lat-bound ov))))
          (list c lat-bound port-bound fe-bound uops busiest)))))

  (defun mca-run (width rob sched nport insns &optional loop-p)
    "Cycle-level OOO block/loop MCA simulation."
    #+ctil (%mca-run width rob sched nport insns loop-p)
    #-ctil (mca-lisp-run width rob sched nport insns loop-p))

  (defun mca-dag-cost (width rob sched nport insns)
    "Analytic steady-state DAG cost: max(port_bound, fe_bound, lat_bound / overlap)."
    #+ctil (%mca-dag-cost width rob sched nport insns)
    #-ctil (mca-lisp-dag-cost width rob sched nport insns))

  (defun mca-cost-units (dag-cost lat-bound &optional (uops 0))
    "Integer matcher units from MCA DAG cost, critical-path latency, and
     fused-domain uops: round(1000 * dag_cost) + round(lat_bound) + round(uops).
     Steady-state throughput (dag_cost) decides; latency and uop count break
     ties so a tighter sequence beats a padded one with the same bottleneck."
    (+ (round (* 1000.0d0 dag-cost)) (round lat-bound) (round uops))))
