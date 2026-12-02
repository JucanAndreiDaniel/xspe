;; src/lib/png.lisp lowered to C: PNGs made by Python's zlib and filters (stored,
;; fixed and dynamic blocks; RGBA, grey 4-bit Adam7 with tRNS, RGB 16-bit with
;; tRNS, a 2-bit palette with alphas, grey+alpha), each pixel against the
;; words Python computed for them (png-ref.py made both)
(in-package :lib)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun hex-list (hex)
    (loop for i from 0 below (length hex) by 2
          collect (parse-integer hex :start i :end (+ i 2) :radix 16))))

(defmacro octets (hex)
  (let ((l (hex-list hex)))
    `(make-array ,(length l) :element-type '(unsigned-byte 8) :initial-contents ',l)))

(declaim (type (simple-array (unsigned-byte 8) (164)) *png0*)
         (type (simple-array (unsigned-byte 8) (122)) *png1*)
         (type (simple-array (unsigned-byte 8) (155)) *png2*)
         (type (simple-array (unsigned-byte 8) (121)) *png3*)
         (type (simple-array (unsigned-byte 8) (437)) *png4*))
(defparameter *png0* (octets "89504e470d0a1a0a0000000d49484452000000050000000408060000004633f5400000002f4944415478da015400abff00a54dca182530bb1d6d132cded6237b2ed91e3f72011fcb1971f8797b6532f80986eb2421d5ecbec05adcb40000003049444154abcd02bbd5d577a255eb8633edfca17b85d5f41cb8ebb103e0aa60a0a4d7037bad858057b40bc6f53b00575e798c29b1f3de097a0000000049454e44ae426082"))
(defparameter *png1* (octets "89504e470d0a1a0a0000000d4948445200000006000000050400000001f1c41fad0000000274524e53000be14114b0000000134944415478da63d8c018c0b489f901cb0486f3018cdcaa07352f3b00000014494441544cdb373027df63f958718fe1846f2f0095790b1741f1549c0000000049454e44ae426082"))
(defparameter *png2* (octets "89504e470d0a1a0a0000000d494844520000000300000003100200000089dafeab0000000674524e534a96d680bd0ecafafc1c000000224944415478da013900c6ff004d7676c37777062df84d5d5c868690590218014a96d680bd0e590169443f00000022494441548b6ac05e9646ac88a5b02b0282b0f34a78f453698dc6043a61c90e9bf23fb77619574f3701ee0000000049454e44ae426082"))
(defparameter *png3* (octets "89504e470d0a1a0a0000000d494844520000000700000003020300000022adfd5600000009504c5445e15338ae1a34004d336203a36d0000000274524e5300809b2b4e18000000084944415478da6348506154cdc1b76d3d0000000949444154677a700000090602bcc1aeae500000000049454e44ae426082"))
(defparameter *png4* (octets "89504e470d0a1a0a0000000d49484452000000200000000c0804000000a91d7732000000b84944415478daa5d03d2cdc011cc6f1ff799cdb4e22d14452123916655043b50b162482054b2b126e3912a18632a88b845b905cbc0cae435b9160b936698a01839790f61624176fc39f7abd1e77f8df712f1ebfd160e1f2d99f3cf92a0a0d3432992f6962167399cf0216b39c557ccf7a5ad8c24ffccc1ef67190a3fcc6093af99b735ce21fae738b3ac8402ce2a080b84314118411c22d6e1044001aae71854bf8e1c305cee1c57f787086539ce0184738c43f1c601f2a12acfa3b114b8aa9c1000000b8494441541511111621712b6e4450048426aec595b8147ee11317f10f1e3c8b92c817a1542dc3f7caf3fae8ad5ab85be2ae58af767d586d586c9c6f9d6dffd5e5ec9dea1f1ffaea707c1f99b4ffe89bb6cd772f77fe6ddf68db6e562d27665d120da158c41ed1687d4e3a712ebc7a6ffca30f9e404963a696edc953dfb98b5ca58b95b335ceda71b3a3c9fed1d6d1696db35906ea86abbf948d154dbdf99933635a48594974e937c33bfefde3d33ddf46704d974e83168b7b01338d8bedf402a50000000049454e44ae426082"))

(defconstant src #x10000)
(defconstant idat #x20000)
(defconstant raw #x30000)
(defconstant dst #x40000)

(defun decode-show (i n argb flip)
  "decode the PNG of N bytes at SRC and print its words, a row a line"
  (declare (type u32 i n) (type (unsigned-byte 1) argb flip))
  (let ((r (png-parse src n 0)))
    (declare (type (signed-byte 32) r))
    (when (= r fmt-ok)
      (setq r (png-decode src n idat raw dst (* 4 *png-width*) argb 0 0 flip)))
    (host-write-string "png ") (host-write-dec i) (host-write-string ": ") (host-write-dec r) (host-newline)
    (when (= r fmt-ok)
      (dotimes (y *png-height*)
        (dotimes (x *png-width*)
          (when (> x 0) (host-write-string " "))
          (host-write-hex (mem-read 32 (+ dst (* 4 (+ x (* y *png-width*))))) 8))
        (host-newline)))))

(define-entry main "main" ()
  (put-table src *png0* 0 164)
  (decode-show 0 164 0 0)
  (put-table src *png1* 0 122)
  (decode-show 1 122 1 0)
  (put-table src *png2* 0 155)
  (decode-show 2 155 0 1)
  (put-table src *png3* 0 121)
  (decode-show 3 121 0 0)
  (put-table src *png4* 0 437)
  (decode-show 4 437 1 0))

#-ctil (main)
