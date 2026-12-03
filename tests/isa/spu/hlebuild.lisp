;; an hle build of the PS3, as configure writes <build>/gen/build.lisp (docs/design.md, "Build switches")
(in-package :core)
(defmodel build :family build :role :build :machine :ps3 :mode :hle :features (:hle))
