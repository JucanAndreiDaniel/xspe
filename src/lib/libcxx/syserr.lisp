;;;; syserr.lisp - <system_error>: errc, the categories, error_code, error_condition, system_error.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "system_error" (:clause "[syserr]" :uses ("utility" "type_traits" "compare" "functional" "stdexcept" "new"))
  (:namespace "std"
    ;; the values are the ABI's errno numbers: names only
    (:enum "errc" (:clause "[system.error.syn]" :scoped t)
      "address_family_not_supported" "address_in_use" "address_not_available" "already_connected"
      "argument_list_too_long" "argument_out_of_domain" "bad_address" "bad_file_descriptor" "bad_message"
      "broken_pipe" "connection_aborted" "connection_already_in_progress" "connection_refused" "connection_reset"
      "cross_device_link" "destination_address_required" "device_or_resource_busy" "directory_not_empty"
      "executable_format_error" "file_exists" "file_too_large" "filename_too_long" "function_not_supported"
      "host_unreachable" "identifier_removed" "illegal_byte_sequence" "inappropriate_io_control_operation"
      "interrupted" "invalid_argument" "invalid_seek" "io_error" "is_a_directory" "message_size" "network_down"
      "network_reset" "network_unreachable" "no_buffer_space" "no_child_process" "no_link" "no_lock_available"
      "no_message" "no_message_available" "no_protocol_option" "no_space_on_device" "no_stream_resources"
      "no_such_device" "no_such_device_or_address" "no_such_file_or_directory" "no_such_process" "not_a_directory"
      "not_a_socket" "not_a_stream" "not_connected" "not_enough_memory" "not_supported" "operation_canceled"
      "operation_in_progress" "operation_not_permitted" "operation_not_supported" "operation_would_block"
      "owner_dead" "permission_denied" "protocol_error" "protocol_not_supported" "read_only_file_system"
      "resource_deadlock_would_occur" "resource_unavailable_try_again" "result_out_of_range" "state_not_recoverable"
      "stream_timeout" "text_file_busy" "timed_out" "too_many_files_open" "too_many_files_open_in_system"
      "too_many_links" "too_many_symbolic_link_levels" "value_too_large" "wrong_protocol_type")
    (:needs :alias "string" (:header "string" :clause "[string.syn]"))
    (:class "is_error_code_enum" (:clause "[system.error.syn]" :template ((:type T)) :key :struct
                                  :bases ((:public "false_type"))))
    (:class "is_error_condition_enum" (:clause "[system.error.syn]" :template ((:type T)) :key :struct
                                       :bases ((:public "false_type"))))
    (:class "is_error_condition_enum" (:clause "[system.error.syn]" :specializes ("errc") :key :struct
                                       :bases ((:public "true_type"))))
    (:variable "is_error_code_enum_v" :bool (:clause "[system.error.syn]" :template ((:type T)) :inline t :constexpr t
                                             :refused "a dependent static member, ::value, has no word"))
    (:variable "is_error_condition_enum_v" :bool
      (:clause "[system.error.syn]" :template ((:type T)) :inline t :constexpr t
       :refused "a dependent static member, ::value, has no word"))

    (:class "error_category" (:clause "[syserr.errcat]")
      (:public
       (:ctor () (:constexpr t :noexcept t) (progn))
       (:dtor (:virtual t :defaulted t))
       (:ctor ((c (:ref (:const "error_category")))) (:deleted t))
       (:method "operator=" ((c (:ref (:const "error_category")))) (:ref "error_category") (:deleted t))
       (:method "name" () (:ptr (:const :char)) (:const t :virtual t :pure t :noexcept t))
       (:method "default_error_condition" ((ev :int)) "error_condition" (:const t :virtual t :noexcept t)
         (ret (make "error_condition" ev (deref this))))
       (:method "equivalent" ((code :int) (condition (:ref (:const "error_condition")))) :bool
         (:const t :virtual t :noexcept t)
         (ret (op "==" (mcall this "default_error_condition" code) condition)))
       (:method "equivalent" ((code (:ref (:const "error_code"))) (condition :int)) :bool
         (:const t :virtual t :noexcept t)
         (ret (and (op "==" (deref this) (mcall code "category")) (= (mcall code "value") condition))))
       (:method "message" ((ev :int)) "std::string" (:const t :virtual t :pure t))
       (:method "operator==" ((rhs (:ref (:const "error_category")))) :bool (:const t :noexcept t)
         (ret (p= this ("addressof" rhs))))
       (:method "operator<=>" ((rhs (:ref (:const "error_category")))) "strong_ordering" (:const t :noexcept t)
         (ret (call (make "compare_three_way") this ("addressof" rhs))))))
    (:needs :class "compare_three_way" (:header "compare" :clause "[comparisons.three.way]"))
    (:class "__generic_category" (:clause "[syserr.errcat.objects]" :bases ((:public "error_category")))
      (:public
       (:method "name" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t) (ret (text "generic")))
       (:method "message" ((ev :int)) "std::string" (:const t :virtual t :override t
                                                    :refused "libc declares no strerror, and std::string is not drafted"))))
    (:variable "__generic_category_object" "__generic_category" (:clause "[syserr.errcat.objects]" :inline t)
      (make "__generic_category"))
    (:function "generic_category" () (:ref (:const "error_category")) (:clause "[syserr.errcat.objects]" :noexcept t)
      (ret "__generic_category_object"))
    (:class "__system_category" (:clause "[syserr.errcat.objects]" :bases ((:public "error_category")))
      (:public
       (:method "name" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t) (ret (text "system")))
       (:method "message" ((ev :int)) "std::string" (:const t :virtual t :override t
                                                    :refused "libc declares no strerror, and std::string is not drafted"))
       (:method "default_error_condition" ((ev :int)) "error_condition" (:const t :virtual t :override t :noexcept t
                                                                          :refused "which values are POSIX errno values is the system's table"))))
    (:variable "__system_category_object" "__system_category" (:clause "[syserr.errcat.objects]" :inline t)
      (make "__system_category"))
    (:function "system_category" () (:ref (:const "error_category")) (:clause "[syserr.errcat.objects]" :noexcept t)
      (ret "__system_category_object"))
    (:class "error_code" (:clause "[syserr.errcode.overview]")
      (:private
       (:field "val_" :int)
       (:field "cat_" (:ptr (:const "error_category"))))
      (:public
       (:ctor () (:noexcept t) (:init ("val_" 0) ("cat_" ("addressof" ("system_category")))))
       (:ctor ((val :int) (cat (:ref (:const "error_category")))) (:noexcept t)
         (:init ("val_" val) ("cat_" ("addressof" cat))))
       (:ctor ((e E)) (:template ((:type E)) :noexcept t :requires ("__is_error_code_enum_v" E))
         (op "=" (deref this) (adl "make_error_code" () e)))
       (:method "assign" ((val :int) (cat (:ref (:const "error_category")))) :void (:noexcept t)
         (op "=" (@ "val_") val)
         (op "=" (@ "cat_") ("addressof" cat)))
       (:method "operator=" ((e E)) (:ref "error_code") (:template ((:type E)) :noexcept t :requires ("__is_error_code_enum_v" E))
         (op "=" (deref this) (adl "make_error_code" () e))
         (ret (deref this)))
       (:method "clear" () :void (:noexcept t) (mcall this "assign" 0 ("system_category")))
       (:method "value" () :int (:const t :noexcept t) (ret (@ "val_")))
       (:method "category" () (:ref (:const "error_category")) (:const t :noexcept t) (ret (deref (@ "cat_"))))
       (:method "message" () "std::string" (:const t)
         (ret (mcall (mcall this "category") "message" (mcall this "value"))))
       (:method "operator bool" () :bool (:const t :explicit t :noexcept t) (ret (/= (@ "val_") 0)))
       (:method "default_error_condition" () "error_condition" (:const t :noexcept t)
         (ret (mcall (mcall this "category") "default_error_condition" (mcall this "value"))))))
    (:variable "__is_error_code_enum_v" :bool (:clause "[syserr.errcode.overview]" :template ((:type E)) :constexpr t)
      (field (make ("is_error_code_enum" E)) "value"))
    (:class "error_condition" (:clause "[syserr.errcondition.overview]")
      (:private
       (:field "val_" :int)
       (:field "cat_" (:ptr (:const "error_category"))))
      (:public
       (:ctor () (:noexcept t) (:init ("val_" 0) ("cat_" ("addressof" ("generic_category")))))
       (:ctor ((val :int) (cat (:ref (:const "error_category")))) (:noexcept t)
         (:init ("val_" val) ("cat_" ("addressof" cat))))
       (:ctor ((e E)) (:template ((:type E)) :noexcept t :requires ("__is_error_condition_enum_v" E))
         (op "=" (deref this) (adl "make_error_condition" () e)))
       (:method "assign" ((val :int) (cat (:ref (:const "error_category")))) :void (:noexcept t)
         (op "=" (@ "val_") val)
         (op "=" (@ "cat_") ("addressof" cat)))
       (:method "operator=" ((e E)) (:ref "error_condition") (:template ((:type E)) :noexcept t :requires ("__is_error_condition_enum_v" E))
         (op "=" (deref this) (adl "make_error_condition" () e))
         (ret (deref this)))
       (:method "clear" () :void (:noexcept t) (mcall this "assign" 0 ("generic_category")))
       (:method "value" () :int (:const t :noexcept t) (ret (@ "val_")))
       (:method "category" () (:ref (:const "error_category")) (:const t :noexcept t) (ret (deref (@ "cat_"))))
       (:method "message" () "std::string" (:const t)
         (ret (mcall (mcall this "category") "message" (mcall this "value"))))
       (:method "operator bool" () :bool (:const t :explicit t :noexcept t) (ret (/= (@ "val_") 0)))))
    (:variable "__is_error_condition_enum_v" :bool (:clause "[syserr.errcondition.overview]" :template ((:type E)) :constexpr t)
      (field (make ("is_error_condition_enum" E)) "value"))
    (:function "make_error_code" ((e "errc")) "error_code"
      (:clause "[syserr.errcode.nonmembers]" :noexcept t)
      (ret (make "error_code" (cast :int e) ("generic_category"))))
    (:function "make_error_condition" ((e "errc")) "error_condition"
      (:clause "[syserr.errcondition.nonmembers]" :noexcept t)
      (ret (make "error_condition" (cast :int e) ("generic_category"))))
    (:function "operator==" ((l (:ref (:const "error_code"))) (r (:ref (:const "error_code")))) :bool
      (:clause "[syserr.compare]" :noexcept t)
      (ret (and (op "==" (mcall l "category") (mcall r "category")) (= (mcall l "value") (mcall r "value")))))
    (:function "operator==" ((code (:ref (:const "error_code"))) (condition (:ref (:const "error_condition")))) :bool
      (:clause "[syserr.compare]" :noexcept t)
      (ret (or (mcall (mcall code "category") "equivalent" (mcall code "value") condition)
               (mcall (mcall condition "category") "equivalent" code (mcall condition "value")))))
    (:function "operator==" ((l (:ref (:const "error_condition"))) (r (:ref (:const "error_condition")))) :bool
      (:clause "[syserr.compare]" :noexcept t)
      (ret (and (op "==" (mcall l "category") (mcall r "category")) (= (mcall l "value") (mcall r "value")))))
    (:function "operator<=>" ((l (:ref (:const "error_code"))) (r (:ref (:const "error_code")))) "strong_ordering"
      (:clause "[syserr.compare]" :noexcept t)
      (let ((c (op "<=>" (mcall l "category") (mcall r "category"))))
        (declare (type "strong_ordering" c))
        (when (op "!=" c 0) (ret c))
        (ret (op "<=>" (mcall l "value") (mcall r "value")))))
    (:function "operator<=>" ((l (:ref (:const "error_condition"))) (r (:ref (:const "error_condition")))) "strong_ordering"
      (:clause "[syserr.compare]" :noexcept t)
      (let ((c (op "<=>" (mcall l "category") (mcall r "category"))))
        (declare (type "strong_ordering" c))
        (when (op "!=" c 0) (ret c))
        (ret (op "<=>" (mcall l "value") (mcall r "value")))))
    (:needs :class "basic_ostream" (:header "ostream" :clause "[ostream]"))
    (:function "operator<<" ((os (:ref ("basic_ostream" CharT Traits))) (ec (:ref (:const "error_code"))))
        (:ref ("basic_ostream" CharT Traits))
      (:clause "[syserr.errcode.nonmembers]" :template ((:type CharT) (:type Traits)))
      (ret (op "<<" (op "<<" (op "<<" os (mcall (mcall ec "category") "name")) (text ":")) (mcall ec "value"))))
    (:class "hash" (:clause "[syserr.hash]" :specializes ("error_code") :key :struct)
      (:method "operator()" ((e (:ref (:const "error_code")))) :size (:const t :noexcept t)
        (ret (call (make ("hash" :int)) (mcall e "value")))))
    (:class "hash" (:clause "[syserr.hash]" :specializes ("error_condition") :key :struct)
      (:method "operator()" ((e (:ref (:const "error_condition")))) :size (:const t :noexcept t)
        (ret (call (make ("hash" :int)) (mcall e "value")))))

    (:class "system_error" (:clause "[syserr.syserr.overview]" :bases ((:public "runtime_error")))
      (:private (:field "ec_" "error_code"))
      (:public
       (:ctor ((ec "error_code") (what_arg (:ref (:const "std::string"))))
         (:refused "what() joins what_arg with the code's message: std::string is not drafted"))
       (:ctor ((ec "error_code") (what_arg (:ptr (:const :char))))
         (:refused "what() joins what_arg with the code's message: std::string is not drafted"))
       (:ctor ((ec "error_code"))
         (:refused "what() joins what_arg with the code's message: std::string is not drafted"))
       (:ctor ((ev :int) (ecat (:ref (:const "error_category"))) (what_arg (:ref (:const "std::string"))))
         (:refused "what() joins what_arg with the code's message: std::string is not drafted"))
       (:ctor ((ev :int) (ecat (:ref (:const "error_category"))) (what_arg (:ptr (:const :char))))
         (:refused "what() joins what_arg with the code's message: std::string is not drafted"))
       (:ctor ((ev :int) (ecat (:ref (:const "error_category"))))
         (:refused "what() joins what_arg with the code's message: std::string is not drafted"))
       (:method "code" () (:ref (:const "error_code")) (:const t :noexcept t) (ret (@ "ec_")))
       (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t
                                                 :refused "the joined text needs std::string"))))))
