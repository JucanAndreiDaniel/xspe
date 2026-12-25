;;;; xma2.lisp - Microsoft's XMA2 (the Xbox 360 and Xbox One audio codec, of the WMA Pro family): packets, frames and PCM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; THE PROVENANCE, PLAINLY. The structure and control flow of this file follow Blackwall's xma2_decoder.cpp
;;;; (src/shims/xma2_decoder.cpp, xma2_decoder.h, xma2_tables.h at commit 1a05e0f, [XMA2SHIM]) step by step: each
;;;; function of the shim has its counterpart here, in the same order, with the same arithmetic. It is a
;;;; translation of that algorithm into Lisp, not a copy of its text. Blackwall is GPL-3.0-or-later, so a port
;;;; with that citation is licence-compatible; whether it is acceptable under the rule of facts only, with no code
;;;; copied, is the maintainer's decision and is open (see src/lib/README.md, "XMA2"). The tables are the shim's
;;;; data, transcribed as literal arrays. The shim's AVX2 path is not used: this decoder is scalar, and computes the
;;;; same on every host. The family (WMA Pro), the packet layout and the code tables are the shim's claims: nothing
;;;; here is checked against hardware, a real stream or a public document.
;;;;
;;;; The correspondence, shim -> here: ParsePacketHeader -> xma-header; Cursor -> xc-bit, xc-bits; NextFrame ->
;;;; xma-next-frame; ReadFrame -> xma-read-frame; Decoder::Bits -> xb-peek, xb-read, xb-flag, xb-signed, xb-over;
;;;; Vlc::Read -> xb-vlc; LargeValue -> xma-large-value; Rotations and Butterflies -> the tables *xma-rot-N* and
;;;; xma-butterflies; ImdctHalf -> xma-imdct-half; GetSineWindow -> *xma-win-N*; WindowOverlapBlock ->
;;;; xma-window-overlap; the constructor -> xma-init; DecodeFrame, Flush -> xma-decode-frame and xma2-decode;
;;;; DecodeInternal -> xma-decode-internal; SubframeLength -> xma-subframe-length; TileHeader -> xma-tile-header;
;;;; ChannelTransform -> xma-channel-transform; ScaleFactors -> xma-scale-factors; Coefficients ->
;;;; xma-coefficients; InverseChannelTransform -> xma-inverse-channel-transform; Subframe -> xma-subframe;
;;;; DecodeXma2Packets -> xma2-decode; ToI16 -> xma-to-i16.
;;;;
;;;; The entry point (xma2-decode EA LEN CHANNELS OUT MAX-FLOATS) decodes a stream of LEN bytes of whole 2 KiB
;;;; packets at guest address EA, and writes its PCM at OUT as interleaved little-endian f32 values in [-1, 1)
;;;; (the 16-bit sample over 32768, as the shim writes it), at 48000 Hz. It returns the sample frames written, or
;;;; 0 for a stream it refuses. A refusal is counted in *XMA-REFUSALS* by its reason.
;;;;
;;;; The state has a fixed size: one decoder (XDEC, with two channel records) and the frame buffer. The packets are
;;;; read from guest memory as the decoder needs them. Run-time code is in the static subset (docs/lisp.md): one-
;;;; dimensional typed arrays, flattened by index arithmetic, no run-time strings, no allocation, no multiple values.
;;;;
;;;; Not here, as the shim leaves them out: loop points, output rates other than 48000 Hz. Refused, not clamped:
;;;; a channel count other than 1 or 2; a length that is not whole packets; a gain exponent outside the table.
;;;;
;;;; The sine windows, the rotations and the gains are IEEE bit patterns folded at compile time from pure-integer
;;;; fixed-point arithmetic (Machin pi, Taylor sin/cos, ln(10)/exp, IEEE-754 RNE): no host libm runs at compile time
;;;; or load time, and every OS gets the same bits. The 2-D tables are flat 1-D arrays.

(in-package :lib)

(defconstant +xma-packet-bytes+ 2048)
(defconstant +xma-packet-bits+ 16384)
(defconstant +xma-header-bits+ 32)
(defconstant +xma-length-bits+ 15)
(defconstant +xma-frame+ 512)
(defconstant +xma-sub+ 128)
(defconstant +xma-bands+ 29)
(defconstant +xma-subs+ 32)
(defconstant +xma-frame-bytes+ 4096)
(defconstant +xma-gain-max+ 400)

;; refusal reasons (*XMA-REFUSALS* counts each)
(defconstant +xma-e-args+ 1)
(defconstant +xma-e-packet+ 2)
(defconstant +xma-e-frame+ 3)
(defconstant +xma-e-decode+ 4)
(defconstant +xma-e-space+ 5)
(defconstant +xma-e-stop+ 6)
(defconstant +xma-e-nan+ 7)

;;; ---- the tables: the shim's xma2_tables.h as data (code lengths, symbols, runs, levels) ----

;;; the types of the global arrays, for the lowering (each one a 1-D array of a known type)
(declaim (type (simple-array (unsigned-byte 16) (28)) *xma-critical-freq*))
(declaim (type (simple-array (unsigned-byte 16) (121)) *xma-scale-sym*))
(declaim (type (simple-array (unsigned-byte 8) (121)) *xma-scale-len*))
(declaim (type (simple-array (unsigned-byte 16) (120)) *xma-scale-rl-sym*))
(declaim (type (simple-array (unsigned-byte 8) (120)) *xma-scale-rl-len*))
(declaim (type (simple-array (unsigned-byte 8) (120)) *xma-scale-rl-run*))
(declaim (type (simple-array (unsigned-byte 8) (120)) *xma-scale-rl-level*))
(declaim (type (simple-array (unsigned-byte 8) (272)) *xma-coef0-lens*))
(declaim (type (simple-array (unsigned-byte 16) (272)) *xma-coef0-syms*))
(declaim (type (simple-array (unsigned-byte 16) (244)) *xma-coef1-sym*))
(declaim (type (simple-array (unsigned-byte 8) (244)) *xma-coef1-len*))
(declaim (type (simple-array (unsigned-byte 16) (272)) *xma-coef0-run*))
(declaim (type (simple-array single-float (272)) *xma-coef0-level*))
(declaim (type (simple-array (unsigned-byte 16) (244)) *xma-coef1-run*))
(declaim (type (simple-array single-float (244)) *xma-coef1-level*))
(declaim (type (simple-array (unsigned-byte 8) (127)) *xma-vec4-lens*))
(declaim (type (simple-array (unsigned-byte 16) (127)) *xma-vec4-syms*))
(declaim (type (simple-array (unsigned-byte 16) (137)) *xma-vec2-sym*))
(declaim (type (simple-array (unsigned-byte 8) (137)) *xma-vec2-len*))
(declaim (type (simple-array (unsigned-byte 16) (101)) *xma-vec1-sym*))
(declaim (type (simple-array (unsigned-byte 8) (101)) *xma-vec1-len*))
(declaim (type (simple-array double-float (382)) *xma-rot-128*))
(declaim (type (simple-array double-float (766)) *xma-rot-256*))
(declaim (type (simple-array double-float (1534)) *xma-rot-512*))
(declaim (type (simple-array single-float (128)) *xma-win-128*))
(declaim (type (simple-array single-float (256)) *xma-win-256*))
(declaim (type (simple-array single-float (512)) *xma-win-512*))
(declaim (type (simple-array single-float (801)) *xma-gain*))
(declaim (type (simple-array (unsigned-byte 32) (8)) *xma-refusals*))
(declaim (type (simple-array (unsigned-byte 8) (4096)) *xma-fbuf*))
(declaim (type (simple-array (unsigned-byte 32) (4)) *xma-vals*))
(declaim (type (simple-array single-float (512)) *xma-tmp*))
(declaim (type (simple-array double-float (256)) *xma-re*))
(declaim (type (simple-array double-float (256)) *xma-im*))
(declaim (type (simple-array (unsigned-byte 64) (121)) *xma-t-scale-codes*))
(declaim (type (simple-array (unsigned-byte 64) (120)) *xma-t-scale-rl-codes*))
(declaim (type (simple-array (unsigned-byte 64) (272)) *xma-t-coef0-codes*))
(declaim (type (simple-array (unsigned-byte 64) (244)) *xma-t-coef1-codes*))
(declaim (type (simple-array (unsigned-byte 64) (127)) *xma-t-vec4-codes*))
(declaim (type (simple-array (unsigned-byte 64) (137)) *xma-t-vec2-codes*))
(declaim (type (simple-array (unsigned-byte 64) (101)) *xma-t-vec1-codes*))
(declaim (type (simple-array (signed-byte 32) (121)) *xma-t-scale-syms*))
(declaim (type (simple-array (signed-byte 32) (120)) *xma-t-scale-rl-syms*))
(declaim (type (simple-array (signed-byte 32) (272)) *xma-t-coef0-syms*))
(declaim (type (simple-array (signed-byte 32) (244)) *xma-t-coef1-syms*))
(declaim (type (simple-array (signed-byte 32) (127)) *xma-t-vec4-syms*))
(declaim (type (simple-array (signed-byte 32) (137)) *xma-t-vec2-syms*))
(declaim (type (simple-array (signed-byte 32) (101)) *xma-t-vec1-syms*))
(declaim (type (simple-array (unsigned-byte 16) (64)) *xma-rev-128*))
(declaim (type (simple-array (unsigned-byte 16) (128)) *xma-rev-256*))
(declaim (type (simple-array (unsigned-byte 16) (256)) *xma-rev-512*))

(defparameter *xma-critical-freq*
  (make-array 28 :element-type '(unsigned-byte 16)
    :initial-contents '(100 200 300 400 510 630 770 920 1080 1270 1480 1720 2000 2320 2700 3150 3700 4400 5300 6400 7700 9500 12000 15500 20675 28575 41375 63875)))

(defparameter *xma-scale-sym*
  (make-array 121 :element-type '(unsigned-byte 16)
    :initial-contents '(58 64 66 65 62 63 68 69 54 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 17 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52 15 16 14 13 12 11 10 0 9 8 7 6 5 4 55 70 3 2 1 35 71 72 73 74 75 76 77 78 79 80 81 82 83 84 85 86 87 88 89 90 91 92 93 94 95 96 97 98 99 100 101 102 103 104 105 106 107 108 109 110 111 112 113 114 115 116 117 118 119 120 18 53 56 57 67 61 59 60)))

(defparameter *xma-scale-len*
  (make-array 121 :element-type '(unsigned-byte 8)
    :initial-contents '(5 6 7 7 5 6 9 10 15 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 13 13 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 19 18 16 11 8 7 3 2 1)))

(defparameter *xma-scale-rl-sym*
  (make-array 120 :element-type '(unsigned-byte 16)
    :initial-contents '(103 80 60 18 56 21 90 58 27 69 84 48 86 47 19 32 78 5 28 53 9 31 38 10 88 25 105 118 23 82 98 110 108 93 68 72 97 81 42 64 4 1 7 14 0 55 61 117 24 44 67 70 99 96 95 2 77 52 111 102 101 46 73 109 51 92 30 11 66 15 16 116 65 57 59 115 12 35 17 41 20 91 26 75 45 107 83 100 89 43 62 37 104 6 39 40 34 79 8 63 87 94 49 50 22 119 33 36 113 106 112 71 85 74 76 114 29 54 13 3)))

(defparameter *xma-scale-rl-len*
  (make-array 120 :element-type '(unsigned-byte 8)
    :initial-contents '(7 11 11 10 10 12 12 11 11 12 15 15 14 13 10 9 6 5 4 5 7 8 8 7 11 12 12 11 12 14 16 16 15 13 10 12 12 12 12 8 4 2 6 7 9 9 9 10 12 12 12 16 18 21 21 21 21 21 21 20 17 15 15 15 14 14 7 7 7 8 8 9 9 10 10 9 7 9 9 9 11 11 12 15 15 14 14 15 15 11 9 9 8 5 8 9 9 7 6 6 12 14 14 13 11 10 9 9 11 12 13 15 15 14 10 7 5 6 6 2)))

(defmacro define-xma-rle-tables (run-name lvl-name run-type lvl-type as-float spec)
  "Expand declarative (level count) or (lo hi count) run-length specs into paired run/level static tables."
  (let* ((pairs (loop for e in spec
                      append (if (= (length e) 3)
                                 (loop for lv from (first e) to (second e) collect (list lv (third e)))
                                 (list e))))
         (runs (loop for (lv cnt) in pairs append (loop for r below cnt collect r)))
         (lvls (loop for (lv cnt) in pairs append (loop repeat cnt collect (if as-float (float lv 1.0f0) lv))))
         (n (length runs)))
    `(progn
       (defparameter ,run-name (make-array ,n :element-type ',run-type :initial-contents ',runs))
       (defparameter ,lvl-name (make-array ,n :element-type ',lvl-type :initial-contents ',lvls)))))

(define-xma-rle-tables *xma-scale-rl-run* *xma-scale-rl-level*
  (unsigned-byte 8) (unsigned-byte 8) nil
  ((0 1) (0 1) (1 1) (2 25) (3 25) (4 25) (5 25) (6 11) (7 2) (8 2) (9 2)))

(defparameter *xma-coef0-lens*
  (make-array 272 :element-type '(unsigned-byte 8)
    :initial-contents '(2 9 14 14 13 12 13 14 15 15 12 10 10 10 13 14 15 15 12 11 13 14 14 13 15 15 14 12 12 8 10 10 15 15 14 13 14 14 13 15 20 20 19 21 21 20 19 17 17 18 18 15 15 13 12 14 15 15 14 15 15 12 11 6 7 8 9 13 13 13 14 14 11 10 7 8 14 14 14 14 12 13 13 12 12 12 11 9 13 14 14 12 11 11 11 9 8 7 14 15 15 14 14 12 13 15 16 17 17 14 12 12 12 15 15 14 14 14 13 13 9 9 11 11 10 7 6 13 15 15 14 14 14 13 14 15 15 13 14 14 14 14 10 9 10 10 11 11 10 8 9 13 14 14 12 11 14 15 15 13 12 14 14 14 14 13 14 14 3 5 8 10 10 15 15 14 14 16 16 15 12 11 11 11 7 8 8 9 12 13 13 12 14 15 15 13 10 11 11 13 14 14 13 14 14 11 10 13 15 15 14 12 11 4 6 6 8 12 12 12 13 13 12 13 13 14 14 13 13 13 9 7 9 11 14 14 13 14 14 13 10 8 7 5 9 12 13 14 15 15 12 12 10 14 14 13 12 13 14 14 12 13 13 12 12 12 9 7 6 3 4 4)))

(defparameter *xma-coef0-syms*
  (make-array 272 :element-type '(unsigned-byte 16)
    :initial-contents '(2 25 111 94 69 58 87 93 136 135 59 37 34 36 82 182 120 138 195 45 168 216 178 86 140 219 186 162 239 18 156 35 127 236 109 85 180 253 88 147 268 264 256 266 270 262 260 248 246 252 258 137 189 230 64 179 146 208 101 118 238 163 46 9 153 0 26 247 169 76 202 131 194 38 13 19 132 106 191 97 65 198 77 62 66 164 48 27 81 183 102 60 47 49 159 227 20 14 112 263 144 217 104 63 79 209 269 250 254 203 241 196 61 220 148 124 185 100 80 78 193 28 50 235 41 1 10 171 226 150 103 114 115 170 105 211 149 249 108 188 107 255 231 155 42 40 55 160 39 21 29 215 234 184 228 51 116 142 145 172 165 181 130 113 117 89 128 204 3 7 154 157 43 141 265 133 225 271 244 221 74 54 56 52 15 222 22 30 83 199 173 73 123 210 143 175 44 53 237 174 139 134 110 218 129 161 213 177 267 151 125 67 223 5 11 192 23 214 243 166 200 176 68 224 187 257 261 232 96 251 31 16 32 57 207 121 91 126 119 99 158 24 212 8 33 70 92 205 240 242 75 197 233 259 190 98 71 201 122 206 72 90 95 84 167 245 229 17 12 4 152 6)))

(defparameter *xma-coef1-sym*
  (make-array 244 :element-type '(unsigned-byte 16)
    :initial-contents '(2 3 102 4 148 134 171 18 11 159 14 156 235 61 38 153 48 49 23 203 208 204 129 94 87 62 174 147 29 191 64 65 146 164 142 132 103 154 165 181 109 30 86 92 239 138 39 50 115 238 228 236 222 216 226 196 192 120 221 51 24 143 7 9 152 136 160 241 66 168 219 113 193 19 173 105 149 15 205 207 125 190 182 68 70 67 137 31 223 116 210 220 198 126 88 41 25 40 73 243 53 195 183 225 52 71 121 89 170 55 69 83 209 108 32 54 122 184 176 42 12 161 6 167 106 20 145 111 43 26 175 107 34 33 197 74 128 232 212 224 202 90 57 227 97 93 140 185 27 16 158 211 56 117 72 166 91 95 80 101 194 127 82 21 144 177 151 10 157 8 5 13 0 213 46 199 35 162 135 169 45 59 114 44 188 186 75 79 118 187 112 139 178 81 110 28 163 133 104 17 22 229 172 217 201 36 218 242 240 234 230 206 200 214 130 131 141 84 76 215 58 231 233 180 77 37 189 179 155 47 96 99 119 63 237 78 85 60 98 100 124 123 150 1)))

(defparameter *xma-coef1-len*
  (make-array 244 :element-type '(unsigned-byte 8)
    :initial-contents '(2 3 3 4 6 9 10 10 8 8 9 14 15 15 13 13 14 14 11 13 19 19 18 17 16 15 15 15 12 12 15 15 14 13 5 4 5 7 9 11 12 12 16 16 15 14 13 14 15 21 21 21 21 20 20 18 17 16 14 14 11 8 6 7 10 12 12 15 15 14 14 14 12 10 10 8 9 9 13 13 17 17 16 15 15 15 13 12 14 15 19 19 18 17 16 13 11 13 15 15 14 12 11 14 14 15 16 16 14 14 15 15 13 11 12 14 16 16 15 13 8 8 5 9 9 10 12 13 13 11 10 10 12 12 12 15 17 20 20 19 18 16 14 14 16 16 15 11 11 9 11 13 14 15 15 13 16 16 15 16 17 17 15 10 10 10 6 7 7 6 4 8 9 13 13 12 12 12 10 9 13 14 14 13 16 16 15 15 15 11 13 14 15 15 12 11 8 6 6 9 10 14 14 13 12 12 20 22 22 21 19 18 18 18 17 17 15 15 15 13 14 14 14 15 15 12 11 10 10 13 16 16 15 14 14 15 15 14 16 16 16 16 11 7)))

(define-xma-rle-tables *xma-coef0-run* *xma-coef0-level*
  (unsigned-byte 16) single-float t
  ((0 1) (0 1) (1 150) (2 40) (3 20) (4 10) (5 5) (6 27 2) (28 1)))

(define-xma-rle-tables *xma-coef1-run* *xma-coef1-level*
  (unsigned-byte 16) single-float t
  ((0 1) (0 1) (1 100) (2 30) (3 10) (4 6) (5 7 3) (8 49 2) (50 52 1)))

(defparameter *xma-vec4-lens*
  (make-array 127 :element-type '(unsigned-byte 8)
    :initial-contents '(1 6 8 10 10 10 10 8 8 10 10 9 8 8 9 12 12 11 12 12 11 9 9 8 8 9 9 8 8 9 9 12 12 12 14 14 13 11 11 9 8 9 9 11 11 10 9 8 6 6 6 6 6 6 11 11 10 11 11 10 10 11 11 9 7 6 7 7 6 6 6 5 7 11 11 10 9 8 6 9 9 10 10 9 8 8 6 6 6 8 8 9 12 12 11 10 8 8 8 10 10 10 10 9 9 8 10 11 11 9 8 8 8 9 9 10 11 12 12 9 9 9 8 8 7 7 7)))

(defparameter *xma-vec4-syms*
  (make-array 127 :element-type '(unsigned-byte 16)
    :initial-contents '(0 4370 275 8195 4146 12545 8225 290 4625 515 20 8706 8210 4355 4131 16385 5121 8961 321 1041 51 4641 546 4610 530 513 8451 4385 4130 33 8211 5 66 4161 1281 81 6 801 8196 8481 8449 4611 531 561 769 12290 8226 19 4097 2 4369 274 4354 4114 12291 16641 12305 49 12321 260 4100 516 21 12546 8466 4353 4371 4626 257 18 17 1 4386 8241 771 4865 8705 8194 4098 12561 276 50 785 4116 8209 4099 273 4113 258 259 4609 35 1026 1025 16401 305 34 529 289 770 12289 4 4145 4356 12306 8193 12801 261 16386 4881 3 514 4129 545 306 36 4101 65 20481 786 4401 4866 8721 291 8450 8465 4115)))

(defparameter *xma-vec2-sym*
  (make-array 137 :element-type '(unsigned-byte 16)
    :initial-contents '(19 165 211 46 75 177 12 86 83 38 133 178 28 104 73 35 52 113 8 101 69 0 71 119 91 179 114 166 10 44 145 66 21 24 146 26 65 5 226 225 15 180 147 115 40 89 134 84 54 42 60 31 193 181 76 148 37 67 33 3 17 2 102 87 116 56 50 20 120 58 29 194 135 97 7 105 13 241 16 45 149 74 98 23 85 70 195 161 129 72 51 36 117 61 11 162 1 4 49 68 9 27 130 39 53 99 25 150 90 103 163 196 210 136 121 41 131 43 164 118 88 81 6 55 59 30 209 14 151 106 82 22 100 132 57 18 34)))

(defparameter *xma-vec2-len*
  (make-array 137 :element-type '(unsigned-byte 8)
    :initial-contents '(5 10 11 11 10 11 11 8 7 7 9 10 10 9 9 5 6 9 9 8 7 3 8 9 10 10 8 10 10 10 10 6 6 8 9 9 7 7 11 12 12 10 9 8 8 9 9 7 7 9 10 11 11 10 10 9 6 6 6 6 6 6 8 8 8 8 5 5 9 9 10 10 9 8 8 9 11 12 12 10 9 9 7 7 7 7 10 10 9 8 5 5 8 10 10 9 7 6 6 6 9 9 8 7 6 7 8 9 9 8 9 10 10 9 9 8 8 9 9 8 8 7 7 7 9 10 11 11 9 9 6 6 7 8 8 4 4)))

(defparameter *xma-vec1-sym*
  (make-array 101 :element-type '(unsigned-byte 16)
    :initial-contents '(7 32 59 60 83 82 62 33 45 61 84 85 1 13 19 25 34 46 47 14 6 64 87 86 63 88 90 35 26 0 48 65 66 36 15 20 91 89 67 49 50 69 92 93 27 5 37 68 71 51 52 70 94 96 38 21 16 4 28 53 95 97 73 39 29 72 98 99 54 40 22 30 55 74 76 56 75 77 17 3 23 41 57 78 79 31 10 9 100 2 11 8 18 42 58 80 81 43 44 24 12)))

(defparameter *xma-vec1-len*
  (make-array 101 :element-type '(unsigned-byte 8)
    :initial-contents '(5 8 10 10 11 11 10 8 9 10 11 11 6 5 6 7 8 9 9 5 5 10 11 11 10 11 11 8 7 7 9 10 10 8 5 6 11 11 10 9 9 10 11 11 7 5 8 10 10 9 9 10 11 11 8 6 5 5 7 9 11 11 10 8 7 10 11 11 9 8 6 7 9 10 10 9 10 10 5 5 6 8 9 10 10 7 4 4 5 5 4 4 5 8 9 10 10 8 8 6 4)))

;;; ---- the bit-reversed order of the m points of each inverse transform (the shim's Rotations) -----------

(defun xma-rev-table (m)
  "the bit-reversal permutation of M points, as the shim's Rotations builds it"
  (let ((rev (make-array m :element-type '(unsigned-byte 16) :initial-element 0))
        (j 0))
    (dotimes (i m)
      (setf (aref rev i) i))
    (loop for i from 1 below m do
      (let ((bit (floor m 2)))
        (loop while (/= 0 (logand j bit)) do
          (setq j (logxor j bit))
          (setq bit (floor bit 2)))
        (setq j (logior j bit))
        (when (< i j)
          (let ((tmp (aref rev i)))
            (setf (aref rev i) (aref rev j))
            (setf (aref rev j) tmp)))))
    rev))

(defparameter *xma-rev-128* (xma-rev-table 64))
(defparameter *xma-rev-256* (xma-rev-table 128))
(defparameter *xma-rev-512* (xma-rev-table 256))

;;; ---- the tables from core's helpers: IEEE bit patterns of the rotations (the shim's Rotations), the sine
;;; windows and the gains 10^(e/20) for e from -400 to 400 (fexp2 of e log2(10)/20); see the file header

(declaim (type (simple-array (unsigned-byte 64) (382)) *xma-rot-128-bits*))
(declaim (type (simple-array (unsigned-byte 64) (766)) *xma-rot-256-bits*))
(declaim (type (simple-array (unsigned-byte 64) (1534)) *xma-rot-512-bits*))
(declaim (type (simple-array (unsigned-byte 32) (128)) *xma-win-128-bits*))
(declaim (type (simple-array (unsigned-byte 32) (256)) *xma-win-256-bits*))
(declaim (type (simple-array (unsigned-byte 32) (512)) *xma-win-512-bits*))
(declaim (type (simple-array (unsigned-byte 32) (801)) *xma-gain-bits*))

(defun xma-doubles (b)
  "the double-float values of the IEEE bit patterns B (core's bits-f64)"
  (let ((r (make-array (length b) :element-type 'double-float :initial-element 0d0)))
    (dotimes (i (length b))
      (setf (aref r i) (bits-f64 (aref b i))))
    r))

(defun xma-singles (b)
  "the single-float values of the IEEE bit patterns B (core's bits-f32)"
  (let ((r (make-array (length b) :element-type 'single-float :initial-element 0f0)))
    (dotimes (i (length b))
      (setf (aref r i) (bits-f32 (aref b i))))
    r))


(defmacro define-xma-trig-tables ()
  "Fold *XMA-ROT-{128,256,512}-BITS*, *XMA-WIN-{128,256,512}-BITS*, and *XMA-GAIN-BITS* at compile time
   via pure-integer 112-bit fixed-point arithmetic (zero host libm, identical IEEE-754 bits on every OS)."
  (let* ((shift 112) (one (ash 1 shift)) (g 16) (sg (+ shift g)))
    (labels ((atan-inv (n)
               (let ((s 0) (term (truncate (ash 1 sg) n)) (n2 (* n n)) (k 0))
                 (loop while (/= term 0) do
                   (let ((add (truncate term (1+ (* 2 k)))))
                     (setq s (if (evenp k) (+ s add) (- s add))
                           term (truncate term n2)
                           k (1+ k))))
                 (ash s (- g))))
             (atanh-inv (n)
               (let ((s 0) (term (truncate (ash 1 sg) n)) (n2 (* n n)) (k 0))
                 (loop while (/= term 0) do
                   (setq s (+ s (truncate term (1+ (* 2 k))))
                         term (truncate term n2)
                         k (1+ k)))
                 (ash s (- g))))
             (fx-exp-small (x)
               (let* ((xg (ash x g)) (s (ash 1 sg)) (term s) (k 1))
                 (loop while (/= term 0) do
                   (setq term (truncate (ash (* term xg) (- sg)) k)
                         s (+ s term)
                         k (1+ k)))
                 (ash s (- g))))
             (f64-to-fx (x)
               (let ((b (f64-bits x)))
                 (if (= (logand b #x7FFFFFFFFFFFFFFF) 0)
                     0
                     (let* ((sgn (ash b -63))
                            (exp (- (logand (ash b -52) #x7FF) 1023))
                            (mant (logior (ash 1 52) (logand b #xFFFFFFFFFFFFF)))
                            (v (ash mant (+ exp (- shift 52)))))
                       (if (= sgn 1) (- v) v)))))
             (fx-sin-cos-small (x)
               (let* ((xg (ash x g))
                      (x2 (ash (* xg xg) (- sg)))
                      (s xg) (c (ash 1 sg)) (ts xg) (tc c))
                 (loop for k from 1 to 18
                       until (and (= tc 0) (= ts 0)) do
                   (setq tc (truncate (ash (* tc x2) (- sg)) (* (1- (* 2 k)) (* 2 k)))
                         c (if (evenp k) (+ c tc) (- c tc))
                         ts (truncate (ash (* ts x2) (- sg)) (* (* 2 k) (1+ (* 2 k))))
                         s (if (evenp k) (+ s ts) (- s ts))))
                 (cons (ash s (- g)) (ash c (- g)))))
             (fx-sin-cos (x half-pi qtr-pi)
               (let* ((neg (< x 0))
                      (ax (if neg (- x) x))
                      (q (truncate ax half-pi))
                      (rem (- ax (* q half-pi)))
                      (sc (if (> rem qtr-pi)
                              (let ((p (fx-sin-cos-small (- half-pi rem))))
                                (cons (cdr p) (car p)))
                              (fx-sin-cos-small rem)))
                      (s1 (car sc)) (c1 (cdr sc))
                      (qm (logand q 3))
                      (s (cond ((= qm 0) s1) ((= qm 1) c1) ((= qm 2) (- s1)) (t (- c1))))
                      (c (cond ((= qm 0) c1) ((= qm 1) (- s1)) ((= qm 2) (- c1)) (t s1))))
                 (cons (if neg (- s) s) c)))
             (rational-to-ieee (num den exp-bits frac-bits)
               (let ((sgn (if (< num 0) 1 0))
                     (a (if (< num 0) (- num) num))
                     (tot (+ exp-bits frac-bits)))
                 (if (= a 0)
                     (ash sgn tot)
                     (let ((bias (1- (ash 1 (1- exp-bits))))
                           (e (- (integer-length a) (integer-length den))))
                       (loop while (if (>= e 0) (< a (ash den e)) (< (ash a (- e)) den))
                             do (decf e))
                       (loop while (if (>= (1+ e) 0) (>= a (ash den (1+ e))) (>= (ash a (- (1+ e))) den))
                             do (incf e))
                       (let* ((sh (- frac-bits e))
                              (n2 (if (>= sh 0) (ash a sh) a))
                              (d2 (if (>= sh 0) den (ash den (- sh))))
                              (q (truncate n2 d2))
                              (r (- n2 (* q d2)))
                              (r2 (ash r 1)))
                         (when (or (> r2 d2) (and (= r2 d2) (= (logand q 1) 1)))
                           (incf q)
                           (when (= q (ash 1 (1+ frac-bits)))
                             (setq q (ash q -1) e (1+ e))))
                         (logior (ash sgn tot)
                                 (ash (+ e bias) frac-bits)
                                 (logand q (1- (ash 1 frac-bits))))))))))
      (let* ((pi-fx (- (* 16 (atan-inv 5)) (* 4 (atan-inv 239))))
             (half-pi (ash pi-fx -1))
             (qtr-pi (ash pi-fx -2))
             (pi-f64 (bits-f64 #x400921FB54442D18))
             (ln10 (+ (* 6 (atanh-inv 3)) (* 2 (atanh-inv 9))))
             (r1 (fx-exp-small (truncate ln10 20)))
             (roots (make-array 20 :initial-element one)))
        (loop for r from 1 below 20 do
          (setf (aref roots r) (ash (* (aref roots (1- r)) r1) (- shift))))
        (flet ((build-rot (n)
                 (let ((m (ash n -1)) (p0 nil) (p1 nil) (p2 nil) (p3 nil) (bf-re nil) (bf-im nil) (half 1))
                   (dotimes (k m)
                     (let* ((sc1 (fx-sin-cos (f64-to-fx (/ (* pi-f64 (float k 1d0)) (float (* 2 m) 1d0))) half-pi qtr-pi))
                            (sc2 (fx-sin-cos (f64-to-fx (/ (* pi-f64 (+ (float k 1d0) 0.25d0)) (float (* 2 m) 1d0))) half-pi qtr-pi)))
                       (push (rational-to-ieee (cdr sc1) one 11 52) p0)
                       (push (if (= k 0) #x8000000000000000 (rational-to-ieee (- (car sc1)) one 11 52)) p1)
                       (push (rational-to-ieee (cdr sc2) one 11 52) p2)
                       (push (rational-to-ieee (- (car sc2)) one 11 52) p3)))
                   (loop while (< half m) do
                     (let* ((sc (fx-sin-cos (f64-to-fx (/ (- pi-f64) (float half 1d0))) half-pi qtr-pi))
                            (step-re (bits-f64 (rational-to-ieee (cdr sc) one 11 52)))
                            (step-im (bits-f64 (rational-to-ieee (car sc) one 11 52)))
                            (wr 1.0d0) (wi 0.0d0))
                       (dotimes (j half)
                         (push (f64-bits wr) bf-re)
                         (push (f64-bits wi) bf-im)
                         (let ((nr (- (* wr step-re) (* wi step-im)))
                               (ni (+ (* wr step-im) (* wi step-re))))
                           (setq wr nr wi ni))))
                     (setq half (ash half 1)))
                   (nconc (nreverse p0) (nreverse p1) (nreverse p2) (nreverse p3) (nreverse bf-re) (nreverse bf-im))))
               (build-win (n)
                 (loop for i below n
                       for sc = (fx-sin-cos (truncate (* (1+ (* 2 i)) pi-fx) (* 4 n)) half-pi qtr-pi)
                       collect (rational-to-ieee (car sc) one 8 23)))
               (build-gain ()
                 (loop for i to 800
                       for e = (- i 400)
                       for q = (floor e 20)
                       for r = (- e (* 20 q))
                       for num = (if (>= q 0) (* (aref roots r) (expt 10 q)) (aref roots r))
                       for den = (if (>= q 0) one (* one (expt 10 (- q))))
                       collect (rational-to-ieee num den 8 23))))
          `(progn
             (defparameter *xma-rot-128-bits* (make-array 382  :element-type '(unsigned-byte 64) :initial-contents ',(build-rot 128)))
             (defparameter *xma-rot-128*      (xma-doubles *xma-rot-128-bits*))
             (defparameter *xma-rot-256-bits* (make-array 766  :element-type '(unsigned-byte 64) :initial-contents ',(build-rot 256)))
             (defparameter *xma-rot-256*      (xma-doubles *xma-rot-256-bits*))
             (defparameter *xma-rot-512-bits* (make-array 1534 :element-type '(unsigned-byte 64) :initial-contents ',(build-rot 512)))
             (defparameter *xma-rot-512*      (xma-doubles *xma-rot-512-bits*))
             (defparameter *xma-win-128-bits* (make-array 128  :element-type '(unsigned-byte 32) :initial-contents ',(build-win 128)))
             (defparameter *xma-win-128*      (xma-singles *xma-win-128-bits*))
             (defparameter *xma-win-256-bits* (make-array 256  :element-type '(unsigned-byte 32) :initial-contents ',(build-win 256)))
             (defparameter *xma-win-256*      (xma-singles *xma-win-256-bits*))
             (defparameter *xma-win-512-bits* (make-array 512  :element-type '(unsigned-byte 32) :initial-contents ',(build-win 512)))
             (defparameter *xma-win-512*      (xma-singles *xma-win-512-bits*))
             (defparameter *xma-gain-bits*    (make-array 801  :element-type '(unsigned-byte 32) :initial-contents ',(build-gain)))
             (defparameter *xma-gain*         (xma-singles *xma-gain-bits*))))))))

(define-xma-trig-tables)

(defparameter *xma-refusals* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *xma-ea* 0)
(defparameter *xma-len* 0)
(defparameter *xma-fbuf* (make-array +xma-frame-bytes+ :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *xf-bits* 0)
(defparameter *xf-has-next* nil)
(defparameter *xf-next* 0)
(defparameter *xc-pos* 0)
(defparameter *xb-pos* 0)
(defparameter *xb-end* 0)
(defparameter *xb-bytes* 0)
(defparameter *hd-ok* nil)
(defparameter *hd-frames* 0)
(defparameter *hd-first* 0)
(defparameter *hd-skip* 0)
(defparameter *xma-vals* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *xma-tmp* (make-array 512 :element-type 'single-float :initial-element 0f0))
(defparameter *xma-re* (make-array 256 :element-type 'double-float :initial-element 0d0))
(defparameter *xma-im* (make-array 256 :element-type 'double-float :initial-element 0d0))

(defun xma-refuse (code)
  "count a refusal of reason CODE and give the result of a refused stream, 0"
  (incf (aref *xma-refusals* code))
  0)

(defun xma-log2 (v)
  "Log2Floor: floor(log2 V) for V >= 1, 0 below"
  (let ((r 0)
        (x v))
    (loop while (> x 1) do
      (setq x (floor x 2))
      (incf r))
    r))

(defmacro xma-byte (off)
  `(wmem-read 8 (+ *xma-ea* ,off)))

(defun xma-zerof (arr from to)
  "fill a single-float array from FROM below TO with 0"
  (dotimes (i (- to from))
    (setf (aref arr (+ from i)) 0f0)))

(defun xma-zeroi (arr from to)
  "fill an integer array from FROM below TO with 0"
  (dotimes (i (- to from))
    (setf (aref arr (+ from i)) 0)))

;;; ---- the stream: packet headers and the bit cursor over the packets ----------------------------

(defun xma-header (index)
  "ParsePacketHeader: the header of packet INDEX into *HD-FRAMES*, *HD-FIRST*, *HD-SKIP*; the result is *HD-OK*"
  (let ((start (* index +xma-packet-bytes+)))
    (setq *hd-ok* nil
          *hd-frames* 0
          *hd-first* 0
          *hd-skip* 0)
    (when (and (<= index (floor *xma-len* +xma-packet-bytes+)) (<= (+ start 4) *xma-len*))
      (let ((h (logior (ash (xma-byte start) 24) (ash (xma-byte (+ start 1)) 16)
                       (ash (xma-byte (+ start 2)) 8) (xma-byte (+ start 3)))))
        (setq *hd-ok* t
              *hd-frames* (ldb (byte 6 26) h)
              *hd-first* (ldb (byte 15 11) h)
              *hd-skip* (ldb (byte 8 0) h))))
    *hd-ok*))

(defun xc-bit ()
  "Cursor::Bit: the next bit of the stream at *XC-POS*. The first bit of a packet is after its header, and a
   packet after another is reached through the skip of the one before. -1 at the end or at a bad header."
  (let ((pos *xc-pos*))
    (when (zerop (mod pos +xma-packet-bits+))
      (let ((previous (floor pos +xma-packet-bits+)))
        (when (> previous 0)
          (unless (xma-header (1- previous))
            (return-from xc-bit -1))
          (setq pos (* (+ previous *hd-skip*) +xma-packet-bits+))))
      (setq pos (+ pos +xma-header-bits+)))
    (setq *xc-pos* pos)
    (let ((byte (floor pos 8)))
      (when (>= byte *xma-len*)
        (return-from xc-bit -1))
      (setq *xc-pos* (1+ pos))
      (ldb (byte 1 (- 7 (mod pos 8))) (xma-byte byte)))))

(defun xc-bits (n)
  "Cursor::ReadBits: N bits, most significant first, or -1"
  (let ((v 0))
    (dotimes (i n)
      (let ((b (xc-bit)))
        (when (< b 0)
          (return-from xc-bits -1))
        (setq v (+ (* v 2) b))))
    v))

(defun xma-next-frame (start end)
  "NextFrame: the frame at bit START of the stream, which ends at bit END. Sets *XF-HAS-NEXT* and *XF-NEXT* (the
   bit where the next frame starts). A frame that ends a packet with no frame of its own moves on to the first
   frame of the next packet that has one."
  (setq *xf-has-next* nil)
  (let ((index (floor start +xma-packet-bits+)))
    (unless (xma-header index)
      (return-from xma-next-frame nil))
    (let* ((frames *hd-frames*)
           (at (+ (* index +xma-packet-bits+) +xma-header-bits+ *hd-first*))
           (number 0)
           (saved *xc-pos*)
           (ok t))
      (loop while (and ok (< at start)) do
        (setq *xc-pos* at)
        (let ((bits (xc-bits +xma-length-bits+)))
          (if (<= bits +xma-length-bits+)
              (setq ok nil)
              (progn
                (incf at bits)
                (incf number)))))
      (setq *xc-pos* saved)
      (unless ok
        (return-from xma-next-frame nil))
      (let* ((last (>= (+ number 1) frames))
             (end-pkt (floor end +xma-packet-bits+))
             (no-frames nil))
        (when (and (/= end-pkt index) (/= (mod end +xma-packet-bits+) 0))
          (setq no-frames (or (not (xma-header end-pkt)) (= *hd-frames* 0))))
        (when (or (= (mod end +xma-packet-bits+) 0) (and last (= end-pkt index)) no-frames)
          (when (= end 0)
            (return-from xma-next-frame nil))
          (let ((prev (floor (- end 1) +xma-packet-bits+)))
            (unless (xma-header prev)
              (return-from xma-next-frame nil))
            (let ((next (+ prev 1 *hd-skip*)))
              (unless (xma-header next)
                (return-from xma-next-frame nil))
              (loop while (= *hd-frames* 0) do
                (setq next (+ next 1 *hd-skip*))
                (unless (xma-header next)
                  (return-from xma-next-frame nil)))
              (setq end (+ (* next +xma-packet-bits+) +xma-header-bits+ *hd-first*)))))
        (when (< (floor end 8) *xma-len*)
          (setq *xf-has-next* t
                *xf-next* end))))
    nil))

(defun xma-read-frame (start)
  "ReadFrame: the frame at bit START into *XMA-FBUF* (its bytes; its length in *XF-BITS*). NIL when no frame is
   there: a length of 15 bits or less, the all-ones length, or the stream's end."
  (setq *xc-pos* start)
  (let ((bits (xc-bits +xma-length-bits+)))
    (when (or (< bits 0) (<= bits +xma-length-bits+) (= bits #x7FFF))
      (return-from xma-read-frame nil))
    (setq *xc-pos* start)
    (dotimes (i (floor bits 8))
      (let ((v (xc-bits 8)))
        (when (< v 0)
          (return-from xma-read-frame nil))
        (setf (aref *xma-fbuf* i) v)))
    (let ((tail (mod bits 8)))
      (when (/= tail 0)
        (let ((v (xc-bits tail)))
          (when (< v 0)
            (return-from xma-read-frame nil))
          (setf (aref *xma-fbuf* (floor bits 8)) (ash v (- 8 tail))))))
    (setq *xf-bits* bits)
    (xma-next-frame start *xc-pos*)
    t))

;;; ---- the frame's bits (Decoder::Bits) ---------------------------------------------------------

(defun xb-peek ()
  "Peek32: the 32 bits at the position, zeros past the frame's bytes"
  (let* ((pos *xb-pos*)
         (byte (floor pos 8))
         (v 0))
    (dotimes (i 5)
      (setq v (+ (* v 256) (if (< (+ byte i) *xb-bytes*) (aref *xma-fbuf* (+ byte i)) 0))))
    (logand (ash v (- (- 8 (mod pos 8)))) #xFFFFFFFF)))

(defun xb-read (n)
  "Read: N bits, most significant first"
  (if (zerop n)
      0
      (let ((v (ash (xb-peek) (- n 32))))
        (incf *xb-pos* n)
        v)))

(defun xb-flag ()
  (/= 0 (xb-read 1)))

(defun xb-signed (n)
  "Signed: N bits as a two's complement number"
  (sext n (xb-read n)))

(defun xb-over ()
  (> *xb-pos* *xb-end*))

;;; ---- the prefix codes (Vlc): codes in the 32-bit space, read by a search of the code starts ------

(defun xma-codes-of (lens)
  "the code starts of a canonical prefix code with the lengths LENS, in the 32-bit space"
  (let* ((count (length lens))
         (codes (make-array count :element-type '(unsigned-byte 64) :initial-element 0))
         (code 0))
    (dotimes (i count)
      (setf (aref codes i) code)
      (incf code (ash 1 (- 32 (aref lens i)))))
    codes))

(defun xma-syms-of (syms count adjust)
  "the symbols of a table, less ADJUST, as signed numbers"
  (let ((out (make-array count :element-type '(signed-byte 32) :initial-element 0)))
    (dotimes (i count)
      (setf (aref out i) (- (aref syms i) adjust)))
    out))

(defun xb-vlc (codes lens syms)
  "Vlc::Read: the symbol of the next code of the table; its length is taken from the bits"
  (let* ((peek (xb-peek))
         (lo 0)
         (hi (length codes)))
    (loop while (< lo hi) do
      (let ((mid (+ lo (floor (- hi lo) 2))))
        (if (<= (aref codes mid) peek)
            (setq lo (1+ mid))
            (setq hi mid))))
    (let ((i (if (> lo 0) (- lo 1) 0)))
      (incf *xb-pos* (aref lens i))
      (aref syms i))))

(defparameter *xma-t-scale-codes* (xma-codes-of *xma-scale-len*))
(defparameter *xma-t-scale-syms* (xma-syms-of *xma-scale-sym* 121 60))
(defparameter *xma-t-scale-rl-codes* (xma-codes-of *xma-scale-rl-len*))
(defparameter *xma-t-scale-rl-syms* (xma-syms-of *xma-scale-rl-sym* 120 0))
(defparameter *xma-t-coef0-codes* (xma-codes-of *xma-coef0-lens*))
(defparameter *xma-t-coef0-syms* (xma-syms-of *xma-coef0-syms* 272 0))
(defparameter *xma-t-coef1-codes* (xma-codes-of *xma-coef1-len*))
(defparameter *xma-t-coef1-syms* (xma-syms-of *xma-coef1-sym* 244 0))
(defparameter *xma-t-vec4-codes* (xma-codes-of *xma-vec4-lens*))
(defparameter *xma-t-vec4-syms* (xma-syms-of *xma-vec4-syms* 127 1))
(defparameter *xma-t-vec2-codes* (xma-codes-of *xma-vec2-len*))
(defparameter *xma-t-vec2-syms* (xma-syms-of *xma-vec2-sym* 137 1))
(defparameter *xma-t-vec1-codes* (xma-codes-of *xma-vec1-len*))
(defparameter *xma-t-vec1-syms* (xma-syms-of *xma-vec1-sym* 101 0))

(defun xma-large-value ()
  "LargeValue: 8, 16, 24 or 31 bits, by the flags that come first"
  (let ((n 8))
    (when (xb-flag)
      (incf n 8)
      (when (xb-flag)
        (incf n 8)
        (when (xb-flag)
          (incf n 7))))
    (xb-read n)))

;;; ---- the transforms: the rotations, the butterflies, the windows -------------------------------

(defun xma-butterflies (rot m re im)
  "the radix-2 butterflies of the m points, the twiddles of each length in turn (the shim's Butterflies)"
  (let ((len 2))
    (loop while (<= len m) do
      (let ((half (floor len 2))
            (base (- (floor len 2) 1))
            (start 0))
        (loop while (< start m) do
          (dotimes (k half)
            (let* ((a (+ start k))
                   (b (+ a half))
                   (wr (aref rot (+ (* 4 m) base k)))
                   (wi (aref rot (+ (* 4 m) (- m 1) base k)))
                   (tr (- (* (aref re b) wr) (* (aref im b) wi)))
                   (ti (+ (* (aref re b) wi) (* (aref im b) wr))))
              (setf (aref re b) (- (aref re a) tr))
              (setf (aref im b) (- (aref im a) ti))
              (setf (aref re a) (+ (aref re a) tr))
              (setf (aref im a) (+ (aref im a) ti))))
          (setq start (+ start len))))
      (setq len (* 2 len)))))

(defun xma-imdct-run (input n out off scale rot rev)
  "ImdctHalf: the inverse transform of the N inputs of INPUT, written to OUT from OFF, scaled"
  (let* ((m (floor n 2))
         (re *xma-re*)
         (im *xma-im*))
    (dotimes (k m)
      (let ((a (float (aref input (* 2 k)) 1d0))
            (b (float (aref input (- n 1 (* 2 k))) 1d0))
            (to (aref rev k)))
        (setf (aref re to) (- (* a (aref rot k)) (* b (aref rot (+ m k)))))
        (setf (aref im to) (+ (* a (aref rot (+ m k))) (* b (aref rot k))))))
    (xma-butterflies rot m re im)
    (dotimes (k m)
      (let ((wr (- (* (aref re k) (aref rot (+ (* 2 m) k))) (* (aref im k) (aref rot (+ (* 3 m) k)))))
            (wi (+ (* (aref re k) (aref rot (+ (* 3 m) k))) (* (aref im k) (aref rot (+ (* 2 m) k))))))
        (setf (aref out (+ off (- n 1 (* 2 k))))
              (* (float wr 1f0) scale))
        (setf (aref out (+ off (* 2 k)))
              (* (- (float wi 1f0)) scale))))))

(defun xma-imdct-half (input n out off scale)
  "ImdctHalf: the inverse transform of the N inputs of INPUT, written to OUT from OFF, scaled"
  (cond ((= n 128) (xma-imdct-run input n out off scale *xma-rot-128* *xma-rev-128*))
        ((= n 256) (xma-imdct-run input n out off scale *xma-rot-256* *xma-rev-256*))
        (t (xma-imdct-run input n out off scale *xma-rot-512* *xma-rev-512*))))

(defun xma-window-overlap (arr start len window)
  "WindowOverlapBlock: the overlap of the LEN values of ARR from START with WINDOW, in place"
  (let* ((half (floor len 2))
         (last (- (* 2 half) 1)))
    (dotimes (k half)
      (let* ((i (+ start k))
             (j (+ start (- last k)))
             (s0 (aref arr i))
             (s1 (aref arr j))
             (wi (aref window k))
             (wj (aref window (- last k))))
        (setf (aref arr i) (- (* s0 wj) (* s1 wi)))
        (setf (aref arr j) (+ (* s0 wi) (* s1 wj)))))))

;;; ---- the decoder's state ------------------------------------------------------------------------

(defstruct (xchan (:conc-name xchan-))
  (prev 512 :type (unsigned-byte 16))
  (transmit nil :type boolean)
  (nsub 0 :type (unsigned-byte 8))
  (sublen (make-array +xma-subs+ :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (32)))
  (cursub 0 :type (unsigned-byte 8))
  (decoded 0 :type (unsigned-byte 16))
  (qstep 0 :type (signed-byte 32))
  (reuse nil :type boolean)
  (sfstep 1 :type (signed-byte 32))
  (maxsf 0 :type (signed-byte 32))
  ;; the scale factors of the two tables, flattened: table t, band b at t*29 + b
  (saved (make-array 58 :element-type '(signed-byte 32) :initial-element 0)
   :type (simple-array (signed-byte 32) (58)))
  (sfidx 0 :type (unsigned-byte 1))
  (sfs 0 :type (unsigned-byte 1))
  (tidx 0 :type (unsigned-byte 8))
  (nvc 0 :type (unsigned-byte 16))
  (coeffs (make-array +xma-frame+ :element-type 'single-float :initial-element 0f0)
   :type (simple-array single-float (512)))
  (out (make-array 768 :element-type 'single-float :initial-element 0f0)
   :type (simple-array single-float (768))))

(defstruct (xdec (:conc-name xdec-))
  (channels 1 :type (unsigned-byte 2))
  (num-sfb (make-array 3 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (3)))
  ;; the band offsets of the three lengths, flattened: length i, band b at i*30 + b
  (sfb (make-array 90 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (90)))
  ;; the scale factor index of each band, flattened: (table i, channel table x, band b) at (i*3 + x)*29 + b
  (sf-offs (make-array 261 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (261)))
  (c0 (make-xchan) :type xchan)
  (c1 (make-xchan) :type xchan)
  (tband (make-array 29 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (29)))
  (chidx (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (2)))
  (cfc 0 :type (unsigned-byte 2))
  (num-bands 0 :type (unsigned-byte 8))
  (table-idx 0 :type (unsigned-byte 8))
  (sub-len 512 :type (unsigned-byte 16))
  (esc-len 0 :type (unsigned-byte 8))
  (transmit-nvc nil :type boolean)
  (transform nil :type boolean)
  (parsed-all nil :type boolean))

(defparameter *xma-d* (make-xdec))

(defun xdec-ch (d c)
  (if (= c 0) (xdec-c0 d) (xdec-c1 d)))

(defun xma-reset-chan (ch)
  "a channel at the start of a stream (the shim's ChannelState{})"
  (setf (xchan-prev ch) 512
        (xchan-transmit ch) nil
        (xchan-nsub ch) 0
        (xchan-cursub ch) 0
        (xchan-decoded ch) 0
        (xchan-qstep ch) 0
        (xchan-reuse ch) nil
        (xchan-sfstep ch) 1
        (xchan-maxsf ch) 0
        (xchan-sfidx ch) 0
        (xchan-sfs ch) 0
        (xchan-tidx ch) 0
        (xchan-nvc ch) 0)
  (xma-zeroi (xchan-sublen ch) 0 32)
  (xma-zeroi (xchan-saved ch) 0 58)
  (xma-zerof (xchan-coeffs ch) 0 512)
  (xma-zerof (xchan-out ch) 0 768))

(defun xma-init (d channels)
  "the constructor: the band offsets of the three subframe lengths at 48000 Hz, and the channels at their start"
  (setf (xdec-channels d) channels
        (xdec-parsed-all d) nil)
  (dotimes (i 3)
    (let ((sublen (ash +xma-frame+ (- i)))
          (band 1)
          (f 0))
      (setf (aref (xdec-sfb d) (+ (* i 30) 0)) 0)
      (loop while (and (< f 28) (< band +xma-bands+)) do
        (when (>= (aref (xdec-sfb d) (+ (* i 30) (- band 1))) sublen)
          (setq f 28))
        (when (< f 28)
          (let ((offset (logand (+ (floor (* sublen 2 (aref *xma-critical-freq* f)) 48000) 2) (lognot 3))))
            (when (> offset (aref (xdec-sfb d) (+ (* i 30) (- band 1))))
              (setf (aref (xdec-sfb d) (+ (* i 30) band)) offset)
              (incf band))
            (when (>= offset sublen)
              (setq f 28))))
        (incf f))
      (setf (aref (xdec-sfb d) (+ (* i 30) (- band 1))) sublen)
      (setf (aref (xdec-num-sfb d) i) (- band 1))))
  (dotimes (i 3)
    (dotimes (b (aref (xdec-num-sfb d) i))
      (let ((offset (ash (ash (- (+ (aref (xdec-sfb d) (+ (* i 30) b))
                                    (aref (xdec-sfb d) (+ (* i 30) (+ b 1))))
                                 1)
                              i)
                         -1)))
        (dotimes (x 3)
          (let ((v 0))
            (loop while (and (< (+ v 1) +xma-bands+)
                             (< (ash (aref (xdec-sfb d) (+ (* x 30) (+ v 1))) x) offset))
                  do (incf v))
            (setf (aref (xdec-sf-offs d) (+ (* (+ (* i 3) x) 29) b)) v))))))
  (xma-reset-chan (xdec-c0 d))
  (xma-reset-chan (xdec-c1 d)))

;;; ---- the frame: its tile header, subframes, scale factors and coefficients ----------------------

(defun xma-subframe-length (offset)
  "SubframeLength: the length of the subframe at OFFSET, or -1 when the stream has none"
  (if (= offset (- +xma-frame+ +xma-sub+))
      +xma-sub+
      (let* ((shift (if (xb-flag) (+ 1 (xb-read 1)) 0))
             (len (ash +xma-frame+ (- shift))))
        (if (< len +xma-sub+) -1 len))))

(defun xma-tile-header (d)
  "TileHeader: the length of each subframe of each channel, in the order the channels take them"
  (let ((nsamp (make-array 2 :element-type '(unsigned-byte 16) :initial-element 0))
        (contains (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
        (chfor (xdec-channels d))
        (minlen 0))
    (dotimes (c (xdec-channels d))
      (setf (xchan-nsub (xdec-ch d c)) 0))
    (let ((fixed (xb-flag)))
      (loop do
        (dotimes (c (xdec-channels d))
          (setf (aref contains c)
                (if (and (= (aref nsamp c) minlen)
                         (or fixed (= chfor 1) (= minlen (- +xma-frame+ +xma-sub+)) (xb-flag)))
                    1 0)))
        (let ((sub (xma-subframe-length minlen)))
          (when (< sub 0)
            (return-from xma-tile-header nil))
          (incf minlen sub)
          (dotimes (c (xdec-channels d))
            (let ((ch (xdec-ch d c)))
              (cond ((= (aref contains c) 1)
                     (when (>= (xchan-nsub ch) +xma-subs+)
                       (return-from xma-tile-header nil))
                     (setf (aref (xchan-sublen ch) (xchan-nsub ch)) sub)
                     (incf (xchan-nsub ch))
                     (incf (aref nsamp c) sub)
                     (when (> (aref nsamp c) +xma-frame+)
                       (return-from xma-tile-header nil)))
                    ((<= (aref nsamp c) minlen)
                     (when (< (aref nsamp c) minlen)
                       (setq chfor 0)
                       (setq minlen (aref nsamp c)))
                     (incf chfor)))))
          (when (or (>= minlen +xma-frame+) (xb-over))
            (return))))
      (not (xb-over)))))

(defun xma-channel-transform (d)
  "ChannelTransform: the mid-side flags of a stereo subframe"
  (setf (xdec-transform d) nil)
  (when (= (xdec-channels d) 1)
    (return-from xma-channel-transform t))
  (when (xb-flag)
    (return-from xma-channel-transform nil))
  (when (= (xdec-cfc d) 2)
    (if (xb-flag)
        (when (xb-flag)
          (return-from xma-channel-transform nil))
        (setf (xdec-transform d) t)))
  (when (xdec-transform d)
    (if (not (xb-flag))
        (dotimes (i (xdec-num-bands d))
          (setf (aref (xdec-tband d) i) (if (xb-flag) 1 0)))
        (dotimes (i +xma-bands+)
          (setf (aref (xdec-tband d) i) 1))))
  t)

(defun xma-scale-factors (d)
  "ScaleFactors: the scale factors of each channel of the subframe, from the table or the run-length code"
  (dotimes (i (xdec-cfc d))
    (let* ((c (aref (xdec-chidx d) i))
           (ch (xdec-ch d c))
           (nb (xdec-num-bands d))
           (saved (xchan-saved ch))
           (target (- 1 (xchan-sfidx ch))))
      (setf (xchan-sfs ch) target)
      (when (xchan-reuse ch)
        (dotimes (band nb)
          (setf (aref saved (+ (* target 29) band))
                (aref saved (+ (* (xchan-sfidx ch) 29)
                               (aref (xdec-sf-offs d)
                                     (+ (* (+ (* (xdec-table-idx d) 3) (xchan-tidx ch)) 29) band)))))))
      (when (or (= (xchan-cursub ch) 0) (xb-flag))
        (if (not (xchan-reuse ch))
            (let ((val 0))
              (setf (xchan-sfstep ch) (+ 1 (xb-read 2)))
              (setq val (floor 45 (xchan-sfstep ch)))
              (dotimes (band nb)
                (incf val (xb-vlc *xma-t-scale-codes* *xma-scale-len* *xma-t-scale-syms*))
                (setf (aref saved (+ (* target 29) band)) val)))
            (let ((band 0))
              (loop while (< band nb) do
                (let ((idx (xb-vlc *xma-t-scale-rl-codes* *xma-scale-rl-len* *xma-t-scale-rl-syms*))
                      (skip 0)
                      (val 0)
                      (negative nil))
                  (cond ((= idx 0)
                         (let ((code (xb-read 14)))
                           (setq skip (ash (logand code #x3F) -1))
                           (setq val (ash code -6))
                           (setq negative (= (logand code 1) 0))))
                        ((= idx 1)
                         (return))
                        (t
                         (setq skip (aref *xma-scale-rl-run* idx))
                         (setq val (aref *xma-scale-rl-level* idx))
                         (setq negative (not (xb-flag)))))
                  (incf band skip)
                  (when (>= band nb)
                    (return-from xma-scale-factors nil))
                  (setf (aref saved (+ (* target 29) band))
                        (+ (aref saved (+ (* target 29) band)) (if negative (- val) val)))
                  (incf band)))))
        (setf (xchan-sfidx ch) target)
        (setf (xchan-tidx ch) (xdec-table-idx d))
        (setf (xchan-reuse ch) t))
      (let ((maxsf (if (> nb 0) (aref saved (* (xchan-sfs ch) 29)) 0)))
        (let ((band 1))
          (loop while (< band nb) do
            (setq maxsf (max maxsf (aref saved (+ (* (xchan-sfs ch) 29) band))))
            (incf band)))
        (setf (xchan-maxsf ch) maxsf)))))

(defun xma-coef-sym (table)
  "the next symbol of coefficient code table TABLE (0 or 1)"
  (if (= table 1)
      (xb-vlc *xma-t-coef1-codes* *xma-coef1-len* *xma-t-coef1-syms*)
      (xb-vlc *xma-t-coef0-codes* *xma-coef0-lens* *xma-t-coef0-syms*)))

(defun xma-coef-run (table code)
  (if (= table 1) (aref *xma-coef1-run* code) (aref *xma-coef0-run* code)))

(defun xma-coef-level (table code)
  (if (= table 1) (aref *xma-coef1-level* code) (aref *xma-coef0-level* code)))

(defun xma-coefficients (d c)
  "Coefficients: the quantized coefficients of channel C: the four-value codes first, then the runs and levels"
  (let* ((ch (xdec-ch d c))
         (table (if (xb-flag) 1 0))
         (coeffs (xchan-coeffs ch))
         (nvc (xchan-nvc ch))
         (sublen (xdec-sub-len d))
         (rl nil)
         (cur 0)
         (zeros 0)
         (vals *xma-vals*))
    (loop while (and (or (xdec-transmit-nvc d) (not rl)) (< (+ cur 3) nvc)) do
      (xma-zeroi vals 0 4)
      (let ((idx (xb-vlc *xma-t-vec4-codes* *xma-vec4-lens* *xma-t-vec4-syms*)))
        (if (< idx 0)
            (let ((i 0))
              (loop while (< i 4) do
                (let ((idx2 (xb-vlc *xma-t-vec2-codes* *xma-vec2-len* *xma-t-vec2-syms*)))
                  (if (< idx2 0)
                      (dotimes (j 2)
                        (let ((x (xb-vlc *xma-t-vec1-codes* *xma-vec1-len* *xma-t-vec1-syms*)))
                          (when (= x (- (length *xma-vec1-len*) 1))
                            (incf x (xma-large-value)))
                          (setf (aref vals (+ i j)) x)))
                      (progn
                        (setf (aref vals i) (ash idx2 -4))
                        (setf (aref vals (+ i 1)) (logand idx2 15)))))
                (setq i (+ i 2))))
            (progn
              (setf (aref vals 0) (ash idx -12))
              (setf (aref vals 1) (logand (ash idx -8) 15))
              (setf (aref vals 2) (logand (ash idx -4) 15))
              (setf (aref vals 3) (logand idx 15)))))
      (dotimes (k 4)
        (let ((v (aref vals k)))
          (if (/= v 0)
              (let ((negative (not (xb-flag))))
                (setf (aref coeffs cur) (if negative (- (float v 1f0)) (float v 1f0)))
                (setq zeros 0))
              (progn
                (setf (aref coeffs cur) 0f0)
                (incf zeros)
                (when (> zeros (ash sublen -8))
                  (setq rl t))))
          (incf cur)))
      (when (xb-over)
        (return-from xma-coefficients nil)))
    (when (< cur sublen)
      (xma-zerof coeffs cur sublen)
      (let ((mask (- sublen 1))
            (offset cur)
            )
        (loop while (< offset sublen) do
          (let ((code (xma-coef-sym table)))
            (cond ((> code 1)
                   (incf offset (xma-coef-run table code))
                   (let* ((negative (not (xb-flag)))
                          (v (xma-coef-level table code)))
                     (setf (aref coeffs (logand offset mask)) (if negative (- v) v))))
                  ((= code 1)
                   (return))
                  (t
                   (let ((value (xma-large-value)))
                     (when (xb-flag)
                       (if (xb-flag)
                           (progn
                             (when (xb-flag)
                               (return))
                             (incf offset (+ (xb-read (xdec-esc-len d)) 4)))
                           (incf offset (+ (xb-read 2) 1))))
                     (let ((negative (not (xb-flag))))
                       (setf (aref coeffs (logand offset mask))
                             (float (if negative (- value) value) 1f0))))))
            (when (xb-over)
              (return-from xma-coefficients nil))
            (incf offset)))))
    t))

(defun xma-inverse-channel-transform (d)
  "InverseChannelTransform: the mid-side pairs back to left and right, or the scale of the other bands"
  (when (or (not (xdec-transform d)) (/= (xdec-cfc d) 2))
    (return-from xma-inverse-channel-transform nil))
  (let* ((sublen (xdec-sub-len d))
         (c0 (xchan-coeffs (xdec-c0 d)))
         (c1 (xchan-coeffs (xdec-c1 d))))
    (dotimes (band (xdec-num-bands d))
      (let* ((sfb-base (* (xdec-table-idx d) 30))
             (start (aref (xdec-sfb d) (+ sfb-base band)))
             (end (min (aref (xdec-sfb d) (+ sfb-base band 1)) sublen)))
        (if (= (aref (xdec-tband d) band) 1)
            (loop for y from start below end do
              (let ((l (aref c0 y))
                    (r (aref c1 y)))
                (setf (aref c0 y) (- l r))
                (setf (aref c1 y) (+ l r))))
            (loop for y from start below end do
              (setf (aref c0 y) (* (aref c0 y) (/ 181f0 128f0)))
              (setf (aref c1 y) (* (aref c1 y) (/ 181f0 128f0)))))))
    t))

(defun xma-subframe (d)
  "Subframe: one subframe of the channels that have one due at the same place: its side information, its scale
   factors and coefficients, the inverse transform, and the overlap into each channel's output"
  (let ((offset 512)
        (sublen 512)
        (total (* 512 (xdec-channels d))))
    (dotimes (c (xdec-channels d))
      (let ((ch (xdec-ch d c)))
        (when (> offset (xchan-decoded ch))
          (setq offset (xchan-decoded ch))
          (setq sublen (aref (xchan-sublen ch) (min (xchan-cursub ch) 31))))))
    (setf (xdec-cfc d) 0)
    (dotimes (c (xdec-channels d))
      (let ((ch (xdec-ch d c)))
        (decf total (xchan-decoded ch))
        (when (and (= offset (xchan-decoded ch))
                   (< (xchan-cursub ch) (xchan-nsub ch))
                   (= sublen (aref (xchan-sublen ch) (xchan-cursub ch))))
          (decf total sublen)
          (incf (xchan-decoded ch) sublen)
          (setf (aref (xdec-chidx d) (xdec-cfc d)) c)
          (incf (xdec-cfc d)))))
    (when (= (xdec-cfc d) 0)
      (return-from xma-subframe nil))
    (when (= total 0)
      (setf (xdec-parsed-all d) t))
    (setf (xdec-table-idx d) (xma-log2 (floor +xma-frame+ sublen)))
    (setf (xdec-num-bands d) (aref (xdec-num-sfb d) (xdec-table-idx d)))
    (setf (xdec-sub-len d) sublen)
    (setf (xdec-esc-len d) (+ 1 (xma-log2 (- sublen 1))))
    (when (xb-flag)
      (let ((skip (xb-read 2)))
        (when (= skip 0)
          (let ((len (xb-read 4)))
            (setq skip (+ 1 (xb-read len)))))
        (incf *xb-pos* skip)))
    (when (xb-flag)
      (return-from xma-subframe nil))
    (unless (xma-channel-transform d)
      (return-from xma-subframe nil))
    (let ((transmit nil))
      (dotimes (i (xdec-cfc d))
        (let ((ch (xdec-ch d (aref (xdec-chidx d) i))))
          (setf (xchan-transmit ch) (xb-flag))
          (when (xchan-transmit ch)
            (setq transmit t))))
      (when transmit
        (setf (xdec-transmit-nvc d) (xb-flag))
        (if (xdec-transmit-nvc d)
            (let ((num-bits (+ 1 (xma-log2 (floor (+ sublen 3) 4)))))
              (dotimes (i (xdec-cfc d))
                (let* ((ch (xdec-ch d (aref (xdec-chidx d) i)))
                       (n (ash (xb-read num-bits) 2)))
                  (when (> n sublen)
                    (return-from xma-subframe nil))
                  (setf (xchan-nvc ch) n))))
            (dotimes (i (xdec-cfc d))
              (setf (xchan-nvc (xdec-ch d (aref (xdec-chidx d) i))) sublen)))
        (let* ((qstep 90)
               (step (xb-signed 6)))
          (incf qstep step)
          (when (or (= step -32) (= step 31))
            (let ((negative (= step -32))
                  (quant 0))
              (loop while (< (+ *xb-pos* 5) *xb-end*) do
                (setq step (xb-read 5))
                (when (/= step 31)
                  (return))
                (incf quant 31))
              (if negative
                  (decf qstep (+ quant step))
                  (incf qstep (+ quant step)))))
          (if (= (xdec-cfc d) 1)
              (setf (xchan-qstep (xdec-ch d (aref (xdec-chidx d) 0))) qstep)
              (let ((mod-len (xb-read 3)))
                (dotimes (i (xdec-cfc d))
                  (let ((ch (xdec-ch d (aref (xdec-chidx d) i))))
                    (setf (xchan-qstep ch) qstep)
                    (when (xb-flag)
                      (if (> mod-len 0)
                          (incf (xchan-qstep ch) (+ 1 (xb-read mod-len)))
                          (incf (xchan-qstep ch) 1)))))))
          (unless (xma-scale-factors d)
            (return-from xma-subframe nil))))
      (dotimes (i (xdec-cfc d))
        (let* ((c (aref (xdec-chidx d) i))
               (ch (xdec-ch d c)))
          (if (and (xchan-transmit ch) (< *xb-pos* *xb-end*))
              (unless (xma-coefficients d c)
                (return-from xma-subframe nil))
              (xma-zerof (xchan-coeffs ch) 0 sublen))))
      (let ((at (+ offset 256)))
        (if transmit
            (let ((scale (/ (/ 2f0 (float sublen 1f0)) 32768f0))
                  (tmp *xma-tmp*))
              (xma-inverse-channel-transform d)
              (dotimes (i (xdec-cfc d))
                (let* ((ch (xdec-ch d (aref (xdec-chidx d) i)))
                       (sf (xchan-saved ch))
                       (row (* (xchan-sfs ch) 29)))
                  (xma-zerof tmp 0 sublen)
                  (dotimes (band (xdec-num-bands d))
                    (let* ((sfb-base (* (xdec-table-idx d) 30))
                           (start (aref (xdec-sfb d) (+ sfb-base band)))
                           (end (min (aref (xdec-sfb d) (+ sfb-base band 1)) sublen))
                           (ex (- (xchan-qstep ch)
                                  (* (- (xchan-maxsf ch) (aref sf (+ row band))) (xchan-sfstep ch)))))
                      (when (or (< ex (- +xma-gain-max+)) (> ex +xma-gain-max+))
                        (return-from xma-subframe nil))
                      (let ((quant (aref *xma-gain* (+ ex +xma-gain-max+))))
                        (loop for s from start below end do
                          (setf (aref tmp s) (* (aref (xchan-coeffs ch) s) quant))))))
                  (xma-imdct-half tmp sublen (xchan-out ch) at scale))))
            (dotimes (i (xdec-cfc d))
              (let ((out (xchan-out (xdec-ch d (aref (xdec-chidx d) i)))))
                (xma-zerof out at (+ at sublen)))))
        (dotimes (i (xdec-cfc d))
          (let* ((ch (xdec-ch d (aref (xdec-chidx d) i)))
                 (winlen (xchan-prev ch))
                 (start (- at (floor winlen 2))))
            (when (< sublen winlen)
              (incf start (floor (- winlen sublen) 2))
              (setq winlen sublen))
            (cond ((= winlen 128) (xma-window-overlap (xchan-out ch) start winlen *xma-win-128*))
                  ((= winlen 256) (xma-window-overlap (xchan-out ch) start winlen *xma-win-256*))
                  (t (xma-window-overlap (xchan-out ch) start winlen *xma-win-512*)))
            (setf (xchan-prev ch) sublen)))
        (dotimes (i (xdec-cfc d))
          (let ((ch (xdec-ch d (aref (xdec-chidx d) i))))
            (when (>= (xchan-cursub ch) (xchan-nsub ch))
              (return-from xma-subframe nil))
            (incf (xchan-cursub ch))))
        (not (xb-over))))))

(defun xma-decode-internal (d len)
  "DecodeInternal: one frame's tile header, its stereo flags and DRC gain, and its subframes"
  (unless (xma-tile-header d)
    (return-from xma-decode-internal nil))
  (when (and (> (xdec-channels d) 1) (xb-flag) (xb-flag))
    (xb-read (* (xdec-channels d) (xdec-channels d) 4)))
  (xb-read 8)
  (when (xb-flag)
    (when (xb-flag)
      (xb-read 10))
    (when (xb-flag)
      (xb-read 10)))
  (setf (xdec-parsed-all d) nil)
  (dotimes (c (xdec-channels d))
    (let ((ch (xdec-ch d c)))
      (setf (xchan-decoded ch) 0)
      (setf (xchan-cursub ch) 0)
      (setf (xchan-reuse ch) nil)))
  (loop until (xdec-parsed-all d) do
    (unless (xma-subframe d)
      (return-from xma-decode-internal nil)))
  (and (not (xb-over)) (<= *xb-pos* len)))

(defun xma-decode-frame (d)
  "DecodeFrame: the frame in *XMA-FBUF* (*XF-BITS* bits) into the channels' output. NIL when it is malformed."
  (let ((bytes (ceiling *xf-bits* 8)))
    (setq *xb-pos* 0)
    (setq *xb-bytes* bytes)
    (setq *xb-end* (min *xf-bits* (* 8 bytes))))
  (let ((len (xb-read +xma-length-bits+)))
    (xma-decode-internal d len)))

(defun xma-to-i16 (v)
  "ToI16: V times 32768, rounded half away from zero, clamped to 16 bits. The result +99999 is a NaN."
  (let ((s (* v 32768f0)))
    (cond ((/= s s) 99999)
          ((>= s 32767f0) 32767)
          ((<= s -32768f0) -32768)
          (t
           (let* ((q (truncate s))
                  (r (- s (float q 1f0))))
             (cond ((>= r 0.5f0) (+ q 1))
                   ((<= r -0.5f0) (- q 1))
                   (t q)))))))

(defun xma-put (addr pcm)
  "one sample, as the shim writes it: the 16-bit value over 32768, as f32 little-endian"
  (wmem-write 32 addr (f32-bits (/ (float pcm 1f0) 32768f0))))

(defun xma2-decode (ea len channels out max-floats)
  "DecodeXma2Packets: the XMA2 stream of LEN bytes (whole packets) at EA, CHANNELS (1 or 2) -> the sample frames
   written as interleaved f32 at OUT, room for MAX-FLOATS floats, or 0 for a stream refused (counted in
   *XMA-REFUSALS*)"
  (declare (type (unsigned-byte 64) ea out) (type (unsigned-byte 32) len channels max-floats))
  (unless (and (or (= channels 1) (= channels 2)) (> len 0) (= (mod len +xma-packet-bytes+) 0))
    (return-from xma2-decode (xma-refuse +xma-e-args+)))
  (setq *xma-ea* ea)
  (setq *xma-len* len)
  (let* ((d *xma-d*)
         (written 0)
         (decoded 0)
         (at 0)
         (max-frames (+ (floor (* len 8) 16) 1)))
    (xma-init d channels)
    (unless (xma-header 0)
      (return-from xma2-decode (xma-refuse +xma-e-packet+)))
    (setq at (+ +xma-header-bits+ *hd-first*))
    (loop while (< decoded max-frames) do
      (unless (xma-read-frame at)
        (when (= decoded 0)
          (return-from xma2-decode (xma-refuse +xma-e-frame+)))
        ;; the shim stops here too: the stream's frames end where the next one cannot be read
        (incf (aref *xma-refusals* +xma-e-stop+))
        (return))
      (unless (xma-decode-frame d)
        (return-from xma2-decode (xma-refuse +xma-e-decode+)))
      (incf decoded)
      (when (> (+ written (* +xma-frame+ channels)) max-floats)
        (return-from xma2-decode (xma-refuse +xma-e-space+)))
      (dotimes (i +xma-frame+)
        (dotimes (c channels)
          (let ((pcm (xma-to-i16 (aref (xchan-out (xdec-ch d c)) i))))
            (when (= pcm 99999)
              (return-from xma2-decode (xma-refuse +xma-e-nan+)))
            (xma-put (+ out (* 4 written)) pcm)
            (incf written))))
      (dotimes (c channels)
        (let ((o (xchan-out (xdec-ch d c))))
          (dotimes (i 256)
            (setf (aref o i) (aref o (+ +xma-frame+ i))))))
      (unless *xf-has-next*
        (return))
      (setq at *xf-next*))
    (when (> (+ written (* 256 channels)) max-floats)
      (return-from xma2-decode (xma-refuse +xma-e-space+)))
    (dotimes (i 256)
      (dotimes (c channels)
        (let ((pcm (xma-to-i16 (aref (xchan-out (xdec-ch d c)) i))))
          (when (= pcm 99999)
            (return-from xma2-decode (xma-refuse +xma-e-nan+)))
          (xma-put (+ out (* 4 written)) pcm)
          (incf written))))
    (floor written channels)))
