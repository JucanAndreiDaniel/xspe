;;;; filesys.lisp - <filesystem>: paths, status values and the predicates over them; every operation on the file
;;;; system is a hole.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "filesystem" (:clause "[filesystems]"
                      :uses ("filesystem" "system_error" "chrono" "utility" "memory" "iosfwd" "cstdint"))
  (:namespace "std"
    (:needs :class "basic_string" (:header "string" :clause "[basic.string]"))
    (:needs :alias "string" (:header "string" :clause "[string.syn]"))
    (:needs :alias "wstring" (:header "string" :clause "[string.syn]"))
    (:needs :alias "u8string" (:header "string" :clause "[string.syn]"))
    (:needs :alias "u16string" (:header "string" :clause "[string.syn]"))
    (:needs :alias "u32string" (:header "string" :clause "[string.syn]"))
    (:needs :class "system_error" (:header "system_error" :clause "[syserr.syserr]"))
    (:needs :class "error_code" (:header "system_error" :clause "[syserr.errcode]"))
    (:needs :class "hash" (:header "functional" :arity 1 :clause "[unord.hash]"))
    (:needs :class "strong_ordering" (:header "compare" :clause "[cmp.strongord]"))
    (:namespace "filesystem"
      (:enum "file_type" (:clause "[fs.enum.file.type]" :scoped t)
        "none" "not_found" "regular" "directory" "symlink" "block" "character" "fifo" "socket" "unknown")
      (:enum "perms" (:clause "[fs.enum.perms]" :scoped t)
        "none" "owner_read" "owner_write" "owner_exec" "owner_all" "group_read" "group_write" "group_exec"
                 "group_all"
        "others_read" "others_write" "others_exec" "others_all" "all" "set_uid" "set_gid" "sticky_bit" "mask"
                 "unknown")
      (:enum "perm_options" (:clause "[fs.enum.perm.opts]" :scoped t) "replace" "add" "remove" "nofollow")
      (:enum "copy_options" (:clause "[fs.enum.copy.opts]" :scoped t)
        "none" "skip_existing" "overwrite_existing" "update_existing" "recursive" "copy_symlinks" "skip_symlinks"
        "directories_only" "create_symlinks" "create_hard_links")
      (:enum "directory_options" (:clause "[fs.enum.dir.opts]" :scoped t)
        "none" "follow_directory_symlink" "skip_permission_denied")
      (:alias "file_time_type" (:clause "[fs.filesystem.syn]") ("chrono::time_point" "chrono::file_clock"))
      (:class "space_info" (:clause "[fs.class.space.info]" :key :struct)
        (:field "capacity" "uintmax_t")
        (:field "free" "uintmax_t")
        (:field "available" "uintmax_t"))

      (:class "path" (:clause "[fs.class.path]")
        (:public
         ;; the native encoding is narrow: a choice of xcc
         (:alias "value_type" () :char)
         (:alias "string_type" () ("basic_string" "value_type"))
         (:enum "format" () "native_format" "generic_format" "auto_format")
         (:ctor () (:noexcept t :defaulted t))
         (:ctor ((p (:ref (:const "path")))) (:defaulted t))
         (:ctor ((p (:rref "path"))) (:noexcept t :defaulted t))
         (:ctor ((source (:rref "string_type")) (fmt "format" :default "format::auto_format")) ()
           (:init ("p_" ("move" source))) (progn))
         (:ctor ((source (:ref (:const Source))) (fmt "format" :default "format::auto_format"))
           (:template ((:type Source)) :refused "not drafted: the source requirements and conversion"))
         (:dtor (:defaulted t))
         (:method "operator=" ((p (:ref (:const "path")))) (:ref "path") (:defaulted t))
         (:method "operator=" ((p (:rref "path"))) (:ref "path") (:noexcept t :defaulted t))
         (:method "operator/=" ((p (:ref (:const "path")))) (:ref "path")
                  (:refused "system: the native path format's roots"))
         (:method "operator+=" ((x (:ref (:const "path")))) (:ref "path") () (op "+=" (@ "p_") (field x "p_")) (ret
                  (deref this)))
         (:method "operator+=" ((x (:ref (:const "string_type")))) (:ref "path") () (op "+=" (@ "p_") x) (ret
                  (deref this)))
         (:method "operator+=" ((x (:ptr (:const "value_type")))) (:ref "path") () (op "+=" (@ "p_") x) (ret
                  (deref this)))
         (:method "operator+=" ((x "value_type")) (:ref "path") () (op "+=" (@ "p_") x) (ret (deref this)))
         (:method "clear" () :void (:noexcept t) (mcall (@ "p_") "clear"))
         (:method "make_preferred" () (:ref "path") (:refused "system: the native path format"))
         (:method "remove_filename" () (:ref "path") (:refused "system: the native path format"))
         (:method "replace_filename" ((r (:ref (:const "path")))) (:ref "path") () (mcall this "remove_filename")
                  (op "/=" (deref this) r) (ret (deref this)))
         (:method "replace_extension" ((r (:ref (:const "path")) :default (make "path"))) (:ref "path")
                  (:refused "system: the native path format"))
         (:method "swap" ((rhs (:ref "path"))) :void (:noexcept t) (mcall (@ "p_") "swap" (field rhs "p_")))
         (:method "native" () (:ref (:const "string_type")) (:const t :noexcept t) (ret (@ "p_")))
         (:method "c_str" () (:ptr (:const "value_type")) (:const t :noexcept t) (ret (mcall (@ "p_") "c_str")))
         (:method "operator string_type" () "string_type" (:const t) (ret (@ "p_")))
         (:method "string" () "std::string" (:const t) (ret (@ "p_")))
         (:method "wstring" () "std::wstring" (:const t :refused "not drafted: the encoding conversion"))
         (:method "u8string" () "std::u8string" (:const t :refused "not drafted: the encoding conversion"))
         (:method "u16string" () "std::u16string" (:const t :refused "not drafted: the encoding conversion"))
         (:method "u32string" () "std::u32string" (:const t :refused "not drafted: the encoding conversion"))
         (:method "generic_string" () "std::string" (:const t :refused "system: the native path format"))
         (:method "generic_wstring" () "std::wstring" (:const t :refused "system: the native path format"))
         (:method "generic_u8string" () "std::u8string" (:const t :refused "system: the native path format"))
         (:method "generic_u16string" () "std::u16string" (:const t :refused "system: the native path format"))
         (:method "generic_u32string" () "std::u32string" (:const t :refused "system: the native path format"))
         (:method "compare" ((p (:ref (:const "path")))) :int (:const t :noexcept t
                  :refused "system: the native path format's elements"))
         (:method "root_name" () "path" (:const t :refused "system: the native path format"))
         (:method "root_directory" () "path" (:const t :refused "system: the native path format"))
         (:method "root_path" () "path" (:const t :refused "system: the native path format"))
         (:method "relative_path" () "path" (:const t :refused "system: the native path format"))
         (:method "parent_path" () "path" (:const t :refused "system: the native path format"))
         (:method "filename" () "path" (:const t :refused "system: the native path format"))
         (:method "stem" () "path" (:const t :refused "system: the native path format"))
         (:method "extension" () "path" (:const t :refused "system: the native path format"))
         (:method "empty" () :bool (:const t :noexcept t :nodiscard t) (ret (mcall (@ "p_") "empty")))
         (:method "has_root_name" () :bool (:const t) (ret (not (mcall (mcall this "root_name") "empty"))))
         (:method "has_root_directory" () :bool (:const t) (ret (not (mcall (mcall this "root_directory")
                  "empty"))))
         (:method "has_root_path" () :bool (:const t) (ret (not (mcall (mcall this "root_path") "empty"))))
         (:method "has_relative_path" () :bool (:const t) (ret (not (mcall (mcall this "relative_path") "empty"))))
         (:method "has_parent_path" () :bool (:const t) (ret (not (mcall (mcall this "parent_path") "empty"))))
         (:method "has_filename" () :bool (:const t) (ret (not (mcall (mcall this "filename") "empty"))))
         (:method "has_stem" () :bool (:const t) (ret (not (mcall (mcall this "stem") "empty"))))
         (:method "has_extension" () :bool (:const t) (ret (not (mcall (mcall this "extension") "empty"))))
         (:method "is_absolute" () :bool (:const t :refused "system: the native path format"))
         (:method "is_relative" () :bool (:const t) (ret (not (mcall this "is_absolute"))))
         (:method "lexically_normal" () "path" (:const t :refused "system: the native path format"))
         (:method "lexically_relative" ((base (:ref (:const "path")))) "path" (:const t
                  :refused "system: the native path format"))
         (:method "lexically_proximate" ((base (:ref (:const "path")))) "path" (:const t
                  :refused "system: the native path format"))
         (:class "iterator" (:clause "[fs.path.itr]" :refused "system: the native path format's elements"))
         (:alias "const_iterator" () "iterator")
         (:method "begin" () "iterator" (:const t :refused "system: the native path format's elements"))
         (:method "end" () "iterator" (:const t :refused "system: the native path format's elements")))
        (:private
         (:field "p_" "string_type")))
      (:function "swap" ((lhs (:ref "path")) (rhs (:ref "path"))) :void
        (:clause "[fs.path.nonmember]" :noexcept t)
        (mcall lhs "swap" rhs))
      (:function "hash_value" ((p (:ref (:const "path")))) :size
        (:clause "[fs.path.nonmember]" :noexcept t :refused "not drafted: the hash of the elements"))
      (:function "u8path" ((source (:ref (:const Source)))) "path"
        (:clause "[depr.fs.path.factory]" :template ((:type Source))
                 :refused "not drafted: the source requirements and conversion"))
      (:class "filesystem_error" (:clause "[fs.class.filesystem.error]" :bases ((:public "system_error")))
        (:public
         (:ctor ((what_arg (:ref (:const "std::string"))) (ec "error_code")) ()
           (:init (:base "system_error" ec what_arg)) (progn))
         (:ctor ((what_arg (:ref (:const "std::string"))) (p1 (:ref (:const "path"))) (ec "error_code")) ()
           (:init (:base "system_error" ec what_arg) ("p1_" p1)) (progn))
         (:ctor ((what_arg (:ref (:const "std::string"))) (p1 (:ref (:const "path"))) (p2 (:ref (:const "path")))
                 (ec "error_code")) ()
           (:init (:base "system_error" ec what_arg) ("p1_" p1) ("p2_" p2)) (progn))
         (:method "path1" () (:ref (:const "filesystem::path")) (:const t :noexcept t) (ret (@ "p1_")))
         (:method "path2" () (:ref (:const "filesystem::path")) (:const t :noexcept t) (ret (@ "p2_")))
         (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t
                                                   :refused "not drafted: the message with the paths")))
        (:private
         (:field "p1_" "filesystem::path")
         (:field "p2_" "filesystem::path")))

      (:class "file_status" (:clause "[fs.class.file.status]")
        (:public
         (:ctor () (:noexcept t) (:init ("(delegate)" "file_type::none")) (progn))
         (:ctor ((ft "file_type") (prms "perms" :default "perms::unknown")) (:explicit t :noexcept t)
           (:init ("type_" ft) ("perms_" prms)) (progn))
         (:method "type" () "file_type" (:const t :noexcept t) (ret (@ "type_")))
         (:method "type" ((ft "file_type")) :void (:noexcept t) (op "=" (@ "type_") ft))
         (:method "permissions" () "perms" (:const t :noexcept t) (ret (@ "perms_")))
         (:method "permissions" ((prms "perms")) :void (:noexcept t) (op "=" (@ "perms_") prms))
         (:friend (:function "operator==" ((lhs (:ref (:const "file_status"))) (rhs (:ref (:const "file_status"))))
                  :bool
                    (:noexcept t)
                    (ret (and (op "==" (mcall lhs "type") (mcall rhs "type"))
                              (op "==" (mcall lhs "permissions") (mcall rhs "permissions")))))))
        (:private
         (:field "type_" "file_type")
         (:field "perms_" "perms")))
      (:function "status_known" ((s "file_status")) :bool
        (:clause "[fs.op.status.known]" :noexcept t)
        (ret (op "!=" (mcall s "type") "file_type::none")))
      (:function "exists" ((s "file_status")) :bool
        (:clause "[fs.op.exists]" :noexcept t)
        (ret (and ("status_known" s) (op "!=" (mcall s "type") "file_type::not_found"))))
      (:function "is_block_file" ((s "file_status")) :bool
        (:clause "[fs.op.is.block.file]" :noexcept t)
        (ret (op "==" (mcall s "type") "file_type::block")))
      (:function "is_character_file" ((s "file_status")) :bool
        (:clause "[fs.op.is.char.file]" :noexcept t)
        (ret (op "==" (mcall s "type") "file_type::character")))
      (:function "is_directory" ((s "file_status")) :bool
        (:clause "[fs.op.is.directory]" :noexcept t)
        (ret (op "==" (mcall s "type") "file_type::directory")))
      (:function "is_fifo" ((s "file_status")) :bool
        (:clause "[fs.op.is.fifo]" :noexcept t)
        (ret (op "==" (mcall s "type") "file_type::fifo")))
      (:function "is_regular_file" ((s "file_status")) :bool
        (:clause "[fs.op.is.regular.file]" :noexcept t)
        (ret (op "==" (mcall s "type") "file_type::regular")))
      (:function "is_socket" ((s "file_status")) :bool
        (:clause "[fs.op.is.socket]" :noexcept t)
        (ret (op "==" (mcall s "type") "file_type::socket")))
      (:function "is_symlink" ((s "file_status")) :bool
        (:clause "[fs.op.is.symlink]" :noexcept t)
        (ret (op "==" (mcall s "type") "file_type::symlink")))
      (:function "is_other" ((s "file_status")) :bool
        (:clause "[fs.op.is.other]" :noexcept t)
        (ret (and ("exists" s) (not ("is_regular_file" s)) (not ("is_directory" s))
                  (not ("is_symlink" s)))))
      (:function "is_block_file" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.block.file]")
        (ret ("is_block_file" ("status" p))))
      (:function "is_block_file" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.block.file]" :noexcept t)
        (ret ("is_block_file" ("status" p ec))))
      (:function "is_character_file" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.char.file]")
        (ret ("is_character_file" ("status" p))))
      (:function "is_character_file" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.char.file]" :noexcept t)
        (ret ("is_character_file" ("status" p ec))))
      (:function "is_directory" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.directory]")
        (ret ("is_directory" ("status" p))))
      (:function "is_directory" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.directory]" :noexcept t)
        (ret ("is_directory" ("status" p ec))))
      (:function "is_fifo" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.fifo]")
        (ret ("is_fifo" ("status" p))))
      (:function "is_fifo" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.fifo]" :noexcept t)
        (ret ("is_fifo" ("status" p ec))))
      (:function "is_regular_file" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.regular.file]")
        (ret ("is_regular_file" ("status" p))))
      (:function "is_regular_file" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.regular.file]" :noexcept t)
        (ret ("is_regular_file" ("status" p ec))))
      (:function "is_socket" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.socket]")
        (ret ("is_socket" ("status" p))))
      (:function "is_socket" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.socket]" :noexcept t)
        (ret ("is_socket" ("status" p ec))))
      (:function "is_symlink" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.symlink]")
        (ret ("is_symlink" ("symlink_status" p))))
      (:function "is_symlink" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.symlink]" :noexcept t)
        (ret ("is_symlink" ("symlink_status" p ec))))
      (:function "is_other" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.other]")
        (ret ("is_other" ("status" p))))
      (:function "is_other" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.other]" :noexcept t)
        (ret ("is_other" ("status" p ec))))
      (:function "exists" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.exists]")
        (ret ("exists" ("status" p))))
      (:function "exists" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.exists]" :noexcept t)
        (ret ("exists" ("status" p ec))))
      (:function "absolute" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.absolute]" :refused "system: the file system"))
      (:function "absolute" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.absolute]" :refused "system: the file system"))
      (:function "canonical" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.canonical]" :refused "system: the file system"))
      (:function "canonical" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.canonical]" :refused "system: the file system"))
      (:function "copy" ((from (:ref (:const "path"))) (to (:ref (:const "path")))) :void
        (:clause "[fs.op.copy]" :refused "system: the file system"))
      (:function "copy" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (ec (:ref "error_code"))) :void
        (:clause "[fs.op.copy]" :refused "system: the file system"))
      (:function "copy" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (options "copy_options")) :void
        (:clause "[fs.op.copy]" :refused "system: the file system"))
      (:function "copy" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (options "copy_options") (ec
               (:ref "error_code"))) :void
        (:clause "[fs.op.copy]" :refused "system: the file system"))
      (:function "copy_file" ((from (:ref (:const "path"))) (to (:ref (:const "path")))) :bool
        (:clause "[fs.op.copy.file]" :refused "system: the file system"))
      (:function "copy_file" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (ec (:ref "error_code")))
               :bool
        (:clause "[fs.op.copy.file]" :refused "system: the file system"))
      (:function "copy_file" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (option "copy_options"))
               :bool
        (:clause "[fs.op.copy.file]" :refused "system: the file system"))
      (:function "copy_file" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (option "copy_options") (ec
               (:ref "error_code"))) :bool
        (:clause "[fs.op.copy.file]" :refused "system: the file system"))
      (:function "copy_symlink" ((from (:ref (:const "path"))) (to (:ref (:const "path")))) :void
        (:clause "[fs.op.copy.symlink]" :refused "system: the file system"))
      (:function "copy_symlink" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (ec (:ref "error_code")))
               :void
        (:clause "[fs.op.copy.symlink]" :refused "system: the file system"))
      (:function "create_directories" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.create.directories]" :refused "system: the file system"))
      (:function "create_directories" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.create.directories]" :refused "system: the file system"))
      (:function "create_directory" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.create.directory]" :refused "system: the file system"))
      (:function "create_directory" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.create.directory]" :refused "system: the file system"))
      (:function "create_directory" ((p (:ref (:const "path"))) (attributes (:ref (:const "path")))) :bool
        (:clause "[fs.op.create.directory]" :refused "system: the file system"))
      (:function "create_directory" ((p (:ref (:const "path"))) (attributes (:ref (:const "path"))) (ec
               (:ref "error_code"))) :bool
        (:clause "[fs.op.create.directory]" :refused "system: the file system"))
      (:function "create_directory_symlink" ((to (:ref (:const "path"))) (new_symlink (:ref (:const "path")))) :void
        (:clause "[fs.op.create.dir.symlk]" :refused "system: the file system"))
      (:function "create_directory_symlink" ((to (:ref (:const "path"))) (new_symlink (:ref (:const "path"))) (ec
               (:ref "error_code"))) :void
        (:clause "[fs.op.create.dir.symlk]" :refused "system: the file system"))
      (:function "create_hard_link" ((to (:ref (:const "path"))) (new_hard_link (:ref (:const "path")))) :void
        (:clause "[fs.op.create.hard.lk]" :refused "system: the file system"))
      (:function "create_hard_link" ((to (:ref (:const "path"))) (new_hard_link (:ref (:const "path"))) (ec
               (:ref "error_code"))) :void
        (:clause "[fs.op.create.hard.lk]" :refused "system: the file system"))
      (:function "create_symlink" ((to (:ref (:const "path"))) (new_symlink (:ref (:const "path")))) :void
        (:clause "[fs.op.create.symlink]" :refused "system: the file system"))
      (:function "create_symlink" ((to (:ref (:const "path"))) (new_symlink (:ref (:const "path"))) (ec
               (:ref "error_code"))) :void
        (:clause "[fs.op.create.symlink]" :refused "system: the file system"))
      (:function "current_path" () "path"
        (:clause "[fs.op.current.path]" :refused "system: the file system"))
      (:function "current_path" ((ec (:ref "error_code"))) "path"
        (:clause "[fs.op.current.path]" :refused "system: the file system"))
      (:function "current_path" ((p (:ref (:const "path")))) :void
        (:clause "[fs.op.current.path]" :refused "system: the file system"))
      (:function "current_path" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :void
        (:clause "[fs.op.current.path]" :refused "system: the file system"))
      (:function "equivalent" ((p (:ref (:const "path"))) (p2 (:ref (:const "path")))) :bool
        (:clause "[fs.op.equivalent]" :refused "system: the file system"))
      (:function "equivalent" ((p (:ref (:const "path"))) (p2 (:ref (:const "path"))) (ec (:ref "error_code")))
               :bool
        (:clause "[fs.op.equivalent]" :refused "system: the file system"))
      (:function "file_size" ((p (:ref (:const "path")))) "uintmax_t"
        (:clause "[fs.op.file.size]" :refused "system: the file system"))
      (:function "file_size" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "uintmax_t"
        (:clause "[fs.op.file.size]" :refused "system: the file system"))
      (:function "hard_link_count" ((p (:ref (:const "path")))) "uintmax_t"
        (:clause "[fs.op.hard.lk.ct]" :refused "system: the file system"))
      (:function "hard_link_count" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "uintmax_t"
        (:clause "[fs.op.hard.lk.ct]" :refused "system: the file system"))
      (:function "is_empty" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.empty]" :refused "system: the file system"))
      (:function "is_empty" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.empty]" :refused "system: the file system"))
      (:function "last_write_time" ((p (:ref (:const "path")))) "file_time_type"
        (:clause "[fs.op.last.write.time]" :refused "system: the file system"))
      (:function "last_write_time" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "file_time_type"
        (:clause "[fs.op.last.write.time]" :refused "system: the file system"))
      (:function "last_write_time" ((p (:ref (:const "path"))) (new_time "file_time_type")) :void
        (:clause "[fs.op.last.write.time]" :refused "system: the file system"))
      (:function "last_write_time" ((p (:ref (:const "path"))) (new_time "file_time_type") (ec (:ref "error_code")))
               :void
        (:clause "[fs.op.last.write.time]" :refused "system: the file system"))
      (:function "permissions" ((p (:ref (:const "path"))) (prms "perms") (opts "perm_options"
               :default "perm_options::replace")) :void
        (:clause "[fs.op.permissions]" :refused "system: the file system"))
      (:function "permissions" ((p (:ref (:const "path"))) (prms "perms") (opts "perm_options"
               :default "perm_options::replace") (ec (:ref "error_code"))) :void
        (:clause "[fs.op.permissions]" :refused "system: the file system"))
      (:function "proximate" ((p (:ref (:const "path"))) (base (:ref (:const "path")))) "path"
        (:clause "[fs.op.proximate]" :refused "system: the file system"))
      (:function "proximate" ((p (:ref (:const "path"))) (base (:ref (:const "path"))) (ec (:ref "error_code")))
               "path"
        (:clause "[fs.op.proximate]" :refused "system: the file system"))
      (:function "proximate" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.proximate]" :refused "system: the file system"))
      (:function "proximate" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.proximate]" :refused "system: the file system"))
      (:function "read_symlink" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.read.symlink]" :refused "system: the file system"))
      (:function "read_symlink" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.read.symlink]" :refused "system: the file system"))
      (:function "relative" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.relative]" :refused "system: the file system"))
      (:function "relative" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.relative]" :refused "system: the file system"))
      (:function "relative" ((p (:ref (:const "path"))) (base (:ref (:const "path")))) "path"
        (:clause "[fs.op.relative]" :refused "system: the file system"))
      (:function "relative" ((p (:ref (:const "path"))) (base (:ref (:const "path"))) (ec (:ref "error_code")))
               "path"
        (:clause "[fs.op.relative]" :refused "system: the file system"))
      (:function "remove" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.remove]" :refused "system: the file system"))
      (:function "remove" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.remove]" :refused "system: the file system"))
      (:function "remove_all" ((p (:ref (:const "path")))) "uintmax_t"
        (:clause "[fs.op.remove.all]" :refused "system: the file system"))
      (:function "remove_all" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "uintmax_t"
        (:clause "[fs.op.remove.all]" :refused "system: the file system"))
      (:function "rename" ((old_p (:ref (:const "path"))) (new_p (:ref (:const "path")))) :void
        (:clause "[fs.op.rename]" :refused "system: the file system"))
      (:function "rename" ((old_p (:ref (:const "path"))) (new_p (:ref (:const "path"))) (ec (:ref "error_code")))
               :void
        (:clause "[fs.op.rename]" :refused "system: the file system"))
      (:function "resize_file" ((p (:ref (:const "path"))) (size "uintmax_t")) :void
        (:clause "[fs.op.resize.file]" :refused "system: the file system"))
      (:function "resize_file" ((p (:ref (:const "path"))) (size "uintmax_t") (ec (:ref "error_code"))) :void
        (:clause "[fs.op.resize.file]" :refused "system: the file system"))
      (:function "space" ((p (:ref (:const "path")))) "space_info"
        (:clause "[fs.op.space]" :refused "system: the file system"))
      (:function "space" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "space_info"
        (:clause "[fs.op.space]" :refused "system: the file system"))
      (:function "status" ((p (:ref (:const "path")))) "file_status"
        (:clause "[fs.op.status]" :refused "system: the file system"))
      (:function "status" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "file_status"
        (:clause "[fs.op.status]" :refused "system: the file system"))
      (:function "symlink_status" ((p (:ref (:const "path")))) "file_status"
        (:clause "[fs.op.symlink.status]" :refused "system: the file system"))
      (:function "symlink_status" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "file_status"
        (:clause "[fs.op.symlink.status]" :refused "system: the file system"))
      (:function "temp_directory_path" () "path"
        (:clause "[fs.op.temp.dir.path]" :refused "system: the file system"))
      (:function "temp_directory_path" ((ec (:ref "error_code"))) "path"
        (:clause "[fs.op.temp.dir.path]" :refused "system: the file system"))
      (:function "weakly_canonical" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.weakly.canonical]" :refused "system: the file system"))
      (:function "weakly_canonical" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.weakly.canonical]" :refused "system: the file system"))
      (:class "directory_entry" (:clause "[fs.class.directory.entry]")
        (:public
         (:ctor () (:noexcept t :defaulted t))
         (:ctor ((p (:ref (:const "filesystem::path")))) (:explicit t :throws ("filesystem_error"))
           (:init ("path_" p))
           (mcall this "refresh"))
         (:method "assign" ((p (:ref (:const "filesystem::path")))) :void ()
           (op "=" (@ "path_") p)
           (mcall this "refresh"))
         (:method "replace_filename" ((p (:ref (:const "filesystem::path")))) :void ()
           (mcall (@ "path_") "replace_filename" p)
           (mcall this "refresh"))
         (:method "refresh" () :void (:refused "system: read the file's attributes"))
         (:method "path" () (:ref (:const "filesystem::path")) (:const t :noexcept t) (ret (@ "path_")))
         (:method "operator const path&" () (:ref (:const "filesystem::path")) (:const t
                  :noexcept t) (ret (@ "path_")))
         (:method "exists" () :bool (:const t) (ret ("filesystem::exists" (mcall this "status"))))
         (:method "is_block_file" () :bool (:const t) (ret ("filesystem::is_block_file" (mcall this "status"))))
         (:method "is_character_file" () :bool (:const t) (ret ("filesystem::is_character_file" (mcall this
                  "status"))))
         (:method "is_directory" () :bool (:const t) (ret ("filesystem::is_directory" (mcall this "status"))))
         (:method "is_fifo" () :bool (:const t) (ret ("filesystem::is_fifo" (mcall this "status"))))
         (:method "is_regular_file" () :bool (:const t) (ret ("filesystem::is_regular_file" (mcall this "status"))))
         (:method "is_socket" () :bool (:const t) (ret ("filesystem::is_socket" (mcall this "status"))))
         (:method "is_symlink" () :bool (:const t) (ret ("filesystem::is_symlink" (mcall this "symlink_status"))))
         (:method "is_other" () :bool (:const t) (ret ("filesystem::is_other" (mcall this "status"))))
         (:method "file_size" () "uintmax_t" (:const t :refused "system: the file's attributes"))
         (:method "hard_link_count" () "uintmax_t" (:const t :refused "system: the file's attributes"))
         (:method "last_write_time" () "file_time_type" (:const t :refused "system: the file's attributes"))
         (:method "status" () "file_status" (:const t :refused "system: the file's attributes"))
         (:method "symlink_status" () "file_status" (:const t :refused "system: the file's attributes"))
         (:method "operator==" ((rhs (:ref (:const "directory_entry")))) :bool (:const t
                  :noexcept t) (ret (op "==" (@ "path_") (field rhs "path_"))))
         (:method "operator<=>" ((rhs (:ref (:const "directory_entry")))) "std::strong_ordering" (:const t
                  :noexcept t) (ret (op "<=>" (@ "path_") (field rhs "path_"))))
)
        (:private
         (:field "path_" "filesystem::path")))
      (:class "directory_iterator" (:clause "[fs.class.directory.iterator]")
        (:public
         (:alias "value_type" () "directory_entry")
         (:alias "difference_type" () :ptrdiff)
         (:alias "pointer" () (:ptr (:const "directory_entry")))
         (:alias "reference" () (:ref (:const "directory_entry")))
         (:ctor () (:noexcept t :defaulted t))
         (:ctor ((p (:ref (:const "path")))) (:explicit t :refused "system: open the directory"))
         (:ctor ((p (:ref (:const "path"))) (options "directory_options")) (:refused "system: open the directory"))
         (:method "operator*" () (:ref (:const "directory_entry")) (:const t :refused "system: the walk's state"))
         (:method "operator->" () (:ptr (:const "directory_entry")) (:const t) (ret ("addressof" (op "*"
                  (deref this)))))
         (:method "operator++" () (:ref "directory_iterator") (:refused "system: read the next entry"))
)
        (:private
         (:field "entry_" "directory_entry")))
      (:function "begin" ((iter "directory_iterator")) "directory_iterator"
               (:clause "[fs.class.directory.iterator.nonmembers]" :noexcept t) (ret iter))
      (:function "end" ((iter "directory_iterator")) "directory_iterator"
               (:clause "[fs.class.directory.iterator.nonmembers]" :noexcept t)
        (ret (make "directory_iterator")))
      (:class "recursive_directory_iterator" (:clause "[fs.class.rec.dir.itr]")
        (:public
         (:alias "value_type" () "directory_entry")
         (:alias "difference_type" () :ptrdiff)
         (:alias "pointer" () (:ptr (:const "directory_entry")))
         (:alias "reference" () (:ref (:const "directory_entry")))
         (:ctor () (:noexcept t :defaulted t))
         (:ctor ((p (:ref (:const "path")))) (:explicit t :refused "system: open the directory"))
         (:ctor ((p (:ref (:const "path"))) (options "directory_options")) (:refused "system: open the directory"))
         (:method "operator*" () (:ref (:const "directory_entry")) (:const t :refused "system: the walk's state"))
         (:method "operator->" () (:ptr (:const "directory_entry")) (:const t) (ret ("addressof" (op "*"
                  (deref this)))))
         (:method "operator++" () (:ref "recursive_directory_iterator") (:refused "system: read the next entry"))
         (:method "options" () "directory_options" (:const t :refused "system: the walk's state"))
         (:method "depth" () :int (:const t :refused "system: the walk's state"))
         (:method "recursion_pending" () :bool (:const t :refused "system: the walk's state"))
         (:method "pop" () :void (:refused "system: leave a directory"))
         (:method "disable_recursion_pending" () :void (:refused "system: the walk's state")))
        (:private
         (:field "entry_" "directory_entry")))
      (:function "begin" ((iter "recursive_directory_iterator")) "recursive_directory_iterator"
               (:clause "[fs.class.rec.dir.itr.nonmembers]" :noexcept t) (ret iter))
      (:function "end" ((iter "recursive_directory_iterator")) "recursive_directory_iterator"
               (:clause "[fs.class.rec.dir.itr.nonmembers]" :noexcept t)
        (ret (make "recursive_directory_iterator")))
)
    (:class "hash" (:clause "[fs.path.hash]" :specializes ("filesystem::path") :key :struct)
      (:method "operator()" ((p (:ref (:const "filesystem::path")))) :size (:const t :noexcept t)
        (ret ("filesystem::hash_value" p))))))
