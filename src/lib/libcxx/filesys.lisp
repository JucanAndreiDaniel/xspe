;;;; filesys.lisp - <filesystem>: paths, status values and the predicates over them; every operation on the file
;;;; system is a hole.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Checked against N4950 [filesystems]: the <filesystem> synopsis and the class synopses (names, parameters,
;;;; defaults, noexcept, explicit, clause names), and the effects that the bodies state for paths, status values,
;;;; directory_entry and the operations. Not checked: the path grammar and its conversions, the effects of the
;;;; operations that stay holes, and the error values that an operation reports.

(in-package :libcxx)

(defcxx "filesystem" (:clause "[filesystems]"
                      :uses ("filesystem" "system_error" "chrono" "utility" "memory" "iosfwd" "cstdint" "compare"))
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
    (:needs :class "basic_string_view" (:header "string_view" :clause "[string.view]"))
    (:needs :class "char_traits" (:header "string" :arity 1 :clause "[char.traits]"))
    (:needs :class "allocator" (:header "memory" :arity 1 :clause "[default.allocator]"))
    (:needs :class "locale" (:header "locale" :clause "[locale]"))
    (:needs :class "basic_ostream" (:header "ostream" :clause "[ostream]"))
    (:needs :class "basic_istream" (:header "istream" :clause "[istream]"))
    (:needs :class "input_iterator_tag" (:header "iterator" :clause "[std.iterator.tags]"))
    (:needs :class "default_sentinel_t" (:header "iterator" :clause "[default.sentinel]"))
    (:needs :function "quoted" (:header "iomanip" :clause "[quoted.manip]"))
    (:namespace "ranges"
      (:needs :variable "enable_borrowed_range" (:header "ranges" :clause "[range.range]"))
      (:needs :variable "enable_view" (:header "ranges" :clause "[range.view]")))
    (:namespace "filesystem"
      (:enum "file_type" (:clause "[fs.enum.file.type]" :scoped t)
        "none" "not_found" "regular" "directory" "symlink" "block" "character" "fifo" "socket" "unknown")
      (:enum "perms" (:clause "[fs.enum.perms]" :scoped t)
       ("none" 0) ("owner_read" (draft 256)) ("owner_write" 128) ("owner_exec" 64) ("owner_all" (draft 448))
       ("group_read" 32) ("group_write" 16) ("group_exec" 8) ("group_all" 56) ("others_read" 4)
       ("others_write" 2) ("others_exec" 1) ("others_all" 7) ("all" (draft 511)) ("set_uid" (draft 2048))
       ("set_gid" (draft 1024)) ("sticky_bit" (draft 512)) ("mask" (draft 4095)) ("unknown" (draft 65535)))
      (:enum "perm_options" (:clause "[fs.enum.perm.opts]" :scoped t) "replace" "add" "remove" "nofollow")
      (:enum "copy_options" (:clause "[fs.enum.copy.opts]" :scoped t)
        "none" "skip_existing" "overwrite_existing" "update_existing" "recursive" "copy_symlinks" "skip_symlinks"
        "directories_only" "create_symlinks" "create_hard_links")
      (:enum "directory_options" (:clause "[fs.enum.dir.opts]" :scoped t)
        "none" "follow_directory_symlink" "skip_permission_denied")
      (:function "operator&" ((x "perms") (y "perms")) "perms" (:clause "[fs.enum.perms]" :constexpr t :noexcept t)
        (ret (cast "perms" (op "&" (cast :int x) (cast :int y)))))
      (:function "operator|" ((x "perms") (y "perms")) "perms" (:clause "[fs.enum.perms]" :constexpr t :noexcept t)
        (ret (cast "perms" (op "|" (cast :int x) (cast :int y)))))
      (:function "operator^" ((x "perms") (y "perms")) "perms" (:clause "[fs.enum.perms]" :constexpr t :noexcept t)
        (ret (cast "perms" (op "^" (cast :int x) (cast :int y)))))
      (:function "operator~" ((x "perms")) "perms" (:clause "[fs.enum.perms]" :constexpr t :noexcept t)
        (ret (cast "perms" (op "~" (cast :int x)))))
      (:function "operator&=" ((x (:ref "perms")) (y "perms")) (:ref "perms") (:clause "[fs.enum.perms]" :noexcept t)
        (op "=" x (op "&" x y))
        (ret x))
      (:function "operator|=" ((x (:ref "perms")) (y "perms")) (:ref "perms") (:clause "[fs.enum.perms]" :noexcept t)
        (op "=" x (op "|" x y))
        (ret x))
      (:function "operator^=" ((x (:ref "perms")) (y "perms")) (:ref "perms") (:clause "[fs.enum.perms]" :noexcept t)
        (op "=" x (op "^" x y))
        (ret x))
      (:function "operator&" ((x "perm_options") (y "perm_options")) "perm_options" (:clause "[fs.enum.perm.opts]"
            :constexpr t :noexcept t)
        (ret (cast "perm_options" (op "&" (cast :int x) (cast :int y)))))
      (:function "operator|" ((x "perm_options") (y "perm_options")) "perm_options" (:clause "[fs.enum.perm.opts]"
            :constexpr t :noexcept t)
        (ret (cast "perm_options" (op "|" (cast :int x) (cast :int y)))))
      (:function "operator^" ((x "perm_options") (y "perm_options")) "perm_options" (:clause "[fs.enum.perm.opts]"
            :constexpr t :noexcept t)
        (ret (cast "perm_options" (op "^" (cast :int x) (cast :int y)))))
      (:function "operator~" ((x "perm_options")) "perm_options" (:clause "[fs.enum.perm.opts]" :constexpr t :noexcept
            t)
        (ret (cast "perm_options" (op "~" (cast :int x)))))
      (:function "operator&=" ((x (:ref "perm_options")) (y "perm_options")) (:ref "perm_options") (:clause
            "[fs.enum.perm.opts]" :noexcept t)
        (op "=" x (op "&" x y))
        (ret x))
      (:function "operator|=" ((x (:ref "perm_options")) (y "perm_options")) (:ref "perm_options") (:clause
            "[fs.enum.perm.opts]" :noexcept t)
        (op "=" x (op "|" x y))
        (ret x))
      (:function "operator^=" ((x (:ref "perm_options")) (y "perm_options")) (:ref "perm_options") (:clause
            "[fs.enum.perm.opts]" :noexcept t)
        (op "=" x (op "^" x y))
        (ret x))
      (:function "operator&" ((x "copy_options") (y "copy_options")) "copy_options" (:clause "[fs.enum.copy.opts]"
            :constexpr t :noexcept t)
        (ret (cast "copy_options" (op "&" (cast :int x) (cast :int y)))))
      (:function "operator|" ((x "copy_options") (y "copy_options")) "copy_options" (:clause "[fs.enum.copy.opts]"
            :constexpr t :noexcept t)
        (ret (cast "copy_options" (op "|" (cast :int x) (cast :int y)))))
      (:function "operator^" ((x "copy_options") (y "copy_options")) "copy_options" (:clause "[fs.enum.copy.opts]"
            :constexpr t :noexcept t)
        (ret (cast "copy_options" (op "^" (cast :int x) (cast :int y)))))
      (:function "operator~" ((x "copy_options")) "copy_options" (:clause "[fs.enum.copy.opts]" :constexpr t :noexcept
            t)
        (ret (cast "copy_options" (op "~" (cast :int x)))))
      (:function "operator&=" ((x (:ref "copy_options")) (y "copy_options")) (:ref "copy_options") (:clause
            "[fs.enum.copy.opts]" :noexcept t)
        (op "=" x (op "&" x y))
        (ret x))
      (:function "operator|=" ((x (:ref "copy_options")) (y "copy_options")) (:ref "copy_options") (:clause
            "[fs.enum.copy.opts]" :noexcept t)
        (op "=" x (op "|" x y))
        (ret x))
      (:function "operator^=" ((x (:ref "copy_options")) (y "copy_options")) (:ref "copy_options") (:clause
            "[fs.enum.copy.opts]" :noexcept t)
        (op "=" x (op "^" x y))
        (ret x))
      (:function "operator&" ((x "directory_options") (y "directory_options")) "directory_options" (:clause
            "[fs.enum.dir.opts]" :constexpr t :noexcept t)
        (ret (cast "directory_options" (op "&" (cast :int x) (cast :int y)))))
      (:function "operator|" ((x "directory_options") (y "directory_options")) "directory_options" (:clause
            "[fs.enum.dir.opts]" :constexpr t :noexcept t)
        (ret (cast "directory_options" (op "|" (cast :int x) (cast :int y)))))
      (:function "operator^" ((x "directory_options") (y "directory_options")) "directory_options" (:clause
            "[fs.enum.dir.opts]" :constexpr t :noexcept t)
        (ret (cast "directory_options" (op "^" (cast :int x) (cast :int y)))))
      (:function "operator~" ((x "directory_options")) "directory_options" (:clause "[fs.enum.dir.opts]" :constexpr t
            :noexcept t)
        (ret (cast "directory_options" (op "~" (cast :int x)))))
      (:function "operator&=" ((x (:ref "directory_options")) (y "directory_options")) (:ref "directory_options")
            (:clause "[fs.enum.dir.opts]" :noexcept t)
        (op "=" x (op "&" x y))
        (ret x))
      (:function "operator|=" ((x (:ref "directory_options")) (y "directory_options")) (:ref "directory_options")
            (:clause "[fs.enum.dir.opts]" :noexcept t)
        (op "=" x (op "|" x y))
        (ret x))
      (:function "operator^=" ((x (:ref "directory_options")) (y "directory_options")) (:ref "directory_options")
            (:clause "[fs.enum.dir.opts]" :noexcept t)
        (op "=" x (op "^" x y))
        (ret x))
      (:alias "file_time_type" (:clause "[fs.filesystem.syn]") ("chrono::time_point" "chrono::file_clock"))
      (:class "space_info" (:clause "[fs.filesystem.syn]" :key :struct)
        (:field "capacity" "uintmax_t")
        (:field "free" "uintmax_t")
        (:field "available" "uintmax_t")
        (:friend (:function "operator==" ((x (:ref (:const "space_info"))) (y (:ref (:const "space_info")))) :bool
                   (:defaulted t))))

      (:class "path" (:clause "[fs.class.path]")
        (:public
         ;; the native encoding is narrow: a choice of xcc
         (:alias "value_type" () :char)
         (:alias "string_type" () ("basic_string" "value_type"))
         (:enum "format" () "native_format" "generic_format" "auto_format")
         (:variable "preferred_separator" "value_type" (:static t :constexpr t :refused "system: the native separator"))
         (:ctor () (:noexcept t :defaulted t))
         (:ctor ((p (:ref (:const "path")))) (:defaulted t))
         (:ctor ((p (:rref "path"))) (:noexcept t :defaulted t))
         (:ctor ((source (:rref "string_type")) (fmt "format" :default "format::auto_format")) ()
           (:init ("p_" ("move" source))) (progn))
         (:ctor ((source (:ref (:const Source))) (fmt "format" :default "format::auto_format"))
           (:template ((:type Source)) :refused "not drafted: the source requirements and conversion"))
         (:ctor ((first InputIterator) (last InputIterator) (fmt "format" :default "format::auto_format"))
           (:template ((:type InputIterator)) :refused "not drafted: the source requirements and conversion"))
         (:ctor ((source (:ref (:const Source))) (loc (:ref (:const "std::locale")))
                 (fmt "format" :default "format::auto_format"))
           (:template ((:type Source)) :refused "not drafted: the source requirements and conversion"))
         (:ctor ((first InputIterator) (last InputIterator) (loc (:ref (:const "std::locale")))
                 (fmt "format" :default "format::auto_format"))
           (:template ((:type InputIterator)) :refused "not drafted: the source requirements and conversion"))
         (:dtor (:defaulted t))
         (:method "operator=" ((p (:ref (:const "path")))) (:ref "path") (:defaulted t))
         (:method "operator=" ((p (:rref "path"))) (:ref "path") (:noexcept t :defaulted t))
         (:method "operator=" ((source (:rref "string_type"))) (:ref "path") ()
           (op "=" (@ "p_") ("move" source))
           (ret (deref this)))
         (:method "operator=" ((source (:ref (:const Source)))) (:ref "path") (:template ((:type Source)) :refused
               "not drafted: the source requirements and conversion"))
         (:method "assign" ((source (:rref "string_type"))) (:ref "path") ()
           (op "=" (@ "p_") ("move" source))
           (ret (deref this)))
         (:method "assign" ((source (:ref (:const Source)))) (:ref "path") (:template ((:type Source)) :refused
               "not drafted: the source requirements and conversion"))
         (:method "assign" ((first InputIterator) (last InputIterator)) (:ref "path") (:template ((:type InputIterator))
               :refused "not drafted: the source requirements and conversion"))
         (:method "operator/=" ((p (:ref (:const "path")))) (:ref "path")
                  (:refused "system: the native path format's roots"))
         (:method "operator+=" ((x (:ref (:const "path")))) (:ref "path") () (op "+=" (@ "p_") (field x "p_")) (ret
                  (deref this)))
         (:method "operator+=" ((x (:ref (:const "string_type")))) (:ref "path") () (op "+=" (@ "p_") x) (ret
                  (deref this)))
         (:method "operator+=" ((x (:ptr (:const "value_type")))) (:ref "path") () (op "+=" (@ "p_") x) (ret
                  (deref this)))
         (:method "operator+=" ((x "value_type")) (:ref "path") () (op "+=" (@ "p_") x) (ret (deref this)))
         (:method "operator/=" ((source (:ref (:const Source)))) (:ref "path") (:template ((:type Source)))
           (ret (op "/=" (deref this) (make "path" source))))
         (:method "append" ((source (:ref (:const Source)))) (:ref "path") (:template ((:type Source)))
           (ret (op "/=" (deref this) (make "path" source))))
         (:method "append" ((first InputIterator) (last InputIterator)) (:ref "path") (:template ((:type
               InputIterator)))
           (ret (op "/=" (deref this) (make "path" first last))))
         (:method "operator+=" ((x ("basic_string_view" "value_type"))) (:ref "path") ()
           (op "+=" (@ "p_") x)
           (ret (deref this)))
         (:method "operator+=" ((x (:ref (:const Source)))) (:ref "path") (:template ((:type Source)))
           (ret (op "+=" (deref this) (mcall (make "path" x) "native"))))
         (:method "concat" ((x (:ref (:const Source)))) (:ref "path") (:template ((:type Source)))
           (ret (op "+=" (deref this) (mcall (make "path" x) "native"))))
         (:method "operator+=" ((x EcharT)) (:ref "path") (:template ((:type EcharT)))
           (ret (op "+=" (deref this) (make ("basic_string_view" EcharT) (addr x) 1))))
         (:method "concat" ((first InputIterator) (last InputIterator)) (:ref "path") (:template ((:type
               InputIterator)))
           (ret (op "+=" (deref this) (make "path" first last))))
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
         (:method "string" ((a (:ref (:const Allocator)) :default (make Allocator))) ("basic_string" EcharT traits
               Allocator)
           (:const t :template ((:type EcharT) (:type traits :default ("char_traits" EcharT)) (:type Allocator :default
                 ("allocator" EcharT))) :refused "not drafted: the encoding conversion"))
         (:method "string" () "std::string" (:const t) (ret (@ "p_")))
         (:method "wstring" () "std::wstring" (:const t :refused "not drafted: the encoding conversion"))
         (:method "u8string" () "std::u8string" (:const t :refused "not drafted: the encoding conversion"))
         (:method "u16string" () "std::u16string" (:const t :refused "not drafted: the encoding conversion"))
         (:method "u32string" () "std::u32string" (:const t :refused "not drafted: the encoding conversion"))
         (:method "generic_string" ((a (:ref (:const Allocator)) :default (make Allocator))) ("basic_string" EcharT
               traits Allocator)
           (:const t :template ((:type EcharT) (:type traits :default ("char_traits" EcharT)) (:type Allocator :default
                 ("allocator" EcharT))) :refused "not drafted: the encoding conversion"))
         (:method "generic_string" () "std::string" (:const t :refused "system: the native path format"))
         (:method "generic_wstring" () "std::wstring" (:const t :refused "system: the native path format"))
         (:method "generic_u8string" () "std::u8string" (:const t :refused "system: the native path format"))
         (:method "generic_u16string" () "std::u16string" (:const t :refused "system: the native path format"))
         (:method "generic_u32string" () "std::u32string" (:const t :refused "system: the native path format"))
         (:method "compare" ((p (:ref (:const "path")))) :int (:const t :noexcept t
                  :refused "system: the native path format's elements"))
         (:method "compare" ((s (:ref (:const "string_type")))) :int (:const t)
           (ret (mcall this "compare" (make "path" s))))
         (:method "compare" ((s ("basic_string_view" "value_type"))) :int (:const t)
           (ret (mcall this "compare" (make "path" s))))
         (:method "compare" ((s (:ptr (:const "value_type")))) :int (:const t)
           (ret (mcall this "compare" (make "path" s))))
         (:method "root_name" () "path" (:const t :refused "system: the native path format"))
         (:method "root_directory" () "path" (:const t :refused "system: the native path format"))
         (:method "root_path" () "path" (:const t) (ret (op "/" (mcall this "root_name") (mcall this
               "root_directory"))))
         (:method "relative_path" () "path" (:const t :refused "system: the native path format"))
         (:method "parent_path" () "path" (:const t :refused "system: the native path format"))
         (:method "filename" () "path" (:const t)
           (if (mcall (mcall this "relative_path") "empty")
               (ret (make "path"))
               (let ((last (mcall this "end")))
                 (declare (type "iterator" last))
                 (ret (op "*" (op "--" last))))))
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
         (:method "lexically_proximate" ((base (:ref (:const "path")))) "path" (:const t)
           (let ((r (mcall this "lexically_relative" base)))
             (declare (type "path" r))
             (if (mcall r "empty") (ret (deref this)) (ret r))))
         (:friend (:function "operator==" ((lhs (:ref (:const "path"))) (rhs (:ref (:const "path")))) :bool
                    (:noexcept t) (ret (= (mcall lhs "compare" rhs) 0))))
         (:friend (:function "operator<=>" ((lhs (:ref (:const "path"))) (rhs (:ref (:const "path"))))
                    "std::strong_ordering" (:noexcept t) (ret (op "<=>" (mcall lhs "compare" rhs) 0))))
         (:friend (:function "operator/" ((lhs (:ref (:const "path"))) (rhs (:ref (:const "path")))) "path" ()
                    (let ((r (make "path" lhs)))
                      (declare (type "path" r))
                      (op "/=" r rhs)
                      (ret r))))
         (:friend (:function "operator<<" ((os (:ref ("basic_ostream" charT traits))) (p (:ref (:const "path"))))
                    (:ref ("basic_ostream" charT traits))
                    (:template ((:type charT) (:type traits)))
                    (op "<<" os ("std::quoted" (mcall p "string")))
                    (ret os)))
         (:friend (:function "operator>>" ((is (:ref ("basic_istream" charT traits))) (p (:ref "path")))
                    (:ref ("basic_istream" charT traits))
                    (:template ((:type charT) (:type traits)))
                    (let ((tmp (make ("basic_string" charT traits))))
                      (declare (type ("basic_string" charT traits) tmp))
                      (op ">>" is ("std::quoted" tmp))
                      (op "=" p (make "path" tmp)))
                    (ret is)))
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
         (:ctor ((x (:ref (:const "file_status")))) (:noexcept t :defaulted t))
         (:ctor ((x (:rref "file_status"))) (:noexcept t :defaulted t))
         (:dtor (:defaulted t))
         (:method "operator=" ((x (:ref (:const "file_status")))) (:ref "file_status") (:noexcept t :defaulted t))
         (:method "operator=" ((x (:rref "file_status"))) (:ref "file_status") (:noexcept t :defaulted t))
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
        (let ((s ("status" p ec)))
          (declare (type "file_status" s))
          (when ("status_known" s) (mcall ec "clear"))
          (ret ("exists" s))))
      (:function "absolute" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.absolute]" :refused "system: the file system"))
      (:function "absolute" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.absolute]" :refused "system: the file system"))
      (:function "canonical" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.canonical]" :refused "system: the file system"))
      (:function "canonical" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.canonical]" :refused "system: the file system"))
      (:function "copy" ((from (:ref (:const "path"))) (to (:ref (:const "path")))) :void
        (:clause "[fs.op.copy]")
        ("copy" from to "copy_options::none"))
      (:function "copy" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (ec (:ref "error_code"))) :void
        (:clause "[fs.op.copy]")
        ("copy" from to "copy_options::none" ec))
      (:function "copy" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (options "copy_options")) :void
        (:clause "[fs.op.copy]" :refused "system: the file system"))
      (:function "copy" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (options "copy_options") (ec (:ref
            "error_code"))) :void
        (:clause "[fs.op.copy]" :refused "system: the file system"))
      (:function "copy_file" ((from (:ref (:const "path"))) (to (:ref (:const "path")))) :bool
        (:clause "[fs.op.copy.file]")
        (ret ("copy_file" from to "copy_options::none")))
      (:function "copy_file" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.copy.file]")
        (ret ("copy_file" from to "copy_options::none" ec)))
      (:function "copy_file" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (option "copy_options")) :bool
        (:clause "[fs.op.copy.file]" :refused "system: the file system"))
      (:function "copy_file" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (option "copy_options") (ec
            (:ref "error_code"))) :bool
        (:clause "[fs.op.copy.file]" :refused "system: the file system"))
      (:function "copy_symlink" ((from (:ref (:const "path"))) (to (:ref (:const "path")))) :void
        (:clause "[fs.op.copy.symlink]" :refused "system: the file system"))
      (:function "copy_symlink" ((from (:ref (:const "path"))) (to (:ref (:const "path"))) (ec (:ref "error_code")))
               :void
        (:clause "[fs.op.copy.symlink]" :noexcept t :refused "system: the file system"))
      (:function "create_directories" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.create.directories]" :refused "system: the file system"))
      (:function "create_directories" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.create.directories]" :refused "system: the file system"))
      (:function "create_directory" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.create.directory]" :refused "system: the file system"))
      (:function "create_directory" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.create.directory]" :noexcept t :refused "system: the file system"))
      (:function "create_directory" ((p (:ref (:const "path"))) (attributes (:ref (:const "path")))) :bool
        (:clause "[fs.op.create.directory]" :refused "system: the file system"))
      (:function "create_directory" ((p (:ref (:const "path"))) (attributes (:ref (:const "path"))) (ec
               (:ref "error_code"))) :bool
        (:clause "[fs.op.create.directory]" :noexcept t :refused "system: the file system"))
      (:function "create_directory_symlink" ((to (:ref (:const "path"))) (new_symlink (:ref (:const "path")))) :void
        (:clause "[fs.op.create.dir.symlk]" :refused "system: the file system"))
      (:function "create_directory_symlink" ((to (:ref (:const "path"))) (new_symlink (:ref (:const "path"))) (ec
               (:ref "error_code"))) :void
        (:clause "[fs.op.create.dir.symlk]" :noexcept t :refused "system: the file system"))
      (:function "create_hard_link" ((to (:ref (:const "path"))) (new_hard_link (:ref (:const "path")))) :void
        (:clause "[fs.op.create.hard.lk]" :refused "system: the file system"))
      (:function "create_hard_link" ((to (:ref (:const "path"))) (new_hard_link (:ref (:const "path"))) (ec
               (:ref "error_code"))) :void
        (:clause "[fs.op.create.hard.lk]" :noexcept t :refused "system: the file system"))
      (:function "create_symlink" ((to (:ref (:const "path"))) (new_symlink (:ref (:const "path")))) :void
        (:clause "[fs.op.create.symlink]" :refused "system: the file system"))
      (:function "create_symlink" ((to (:ref (:const "path"))) (new_symlink (:ref (:const "path"))) (ec
               (:ref "error_code"))) :void
        (:clause "[fs.op.create.symlink]" :noexcept t :refused "system: the file system"))
      (:function "current_path" () "path"
        (:clause "[fs.op.current.path]" :refused "system: the file system"))
      (:function "current_path" ((ec (:ref "error_code"))) "path"
        (:clause "[fs.op.current.path]" :refused "system: the file system"))
      (:function "current_path" ((p (:ref (:const "path")))) :void
        (:clause "[fs.op.current.path]" :refused "system: the file system"))
      (:function "current_path" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :void
        (:clause "[fs.op.current.path]" :noexcept t :refused "system: the file system"))
      (:function "equivalent" ((p (:ref (:const "path"))) (p2 (:ref (:const "path")))) :bool
        (:clause "[fs.op.equivalent]" :refused "system: the file system"))
      (:function "equivalent" ((p (:ref (:const "path"))) (p2 (:ref (:const "path"))) (ec (:ref "error_code")))
               :bool
        (:clause "[fs.op.equivalent]" :noexcept t :refused "system: the file system"))
      (:function "file_size" ((p (:ref (:const "path")))) "uintmax_t"
        (:clause "[fs.op.file.size]" :refused "system: the file system"))
      (:function "file_size" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "uintmax_t"
        (:clause "[fs.op.file.size]" :noexcept t :refused "system: the file system"))
      (:function "hard_link_count" ((p (:ref (:const "path")))) "uintmax_t"
        (:clause "[fs.op.hard.lk.ct]" :refused "system: the file system"))
      (:function "hard_link_count" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "uintmax_t"
        (:clause "[fs.op.hard.lk.ct]" :noexcept t :refused "system: the file system"))
      (:function "is_empty" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.is.empty]")
        (let ((s ("status" p)))
          (declare (type "file_status" s))
          
          (if ("is_directory" s)
              (let ((itr (make "directory_iterator" p)))
                (declare (type "directory_iterator" itr))
                
                (ret (op "==" itr (make "directory_iterator"))))
              (let ((sz ("file_size" p)))
                (declare (type "uintmax_t" sz))
                
                (ret (op "==" sz 0))))))
      (:function "is_empty" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.is.empty]")
        (let ((s ("status" p ec)))
          (declare (type "file_status" s))
          (when (op "!=" ec (make "std::error_code")) (ret nil))
          (if ("is_directory" s)
              (let ((itr (make "directory_iterator" p ec)))
                (declare (type "directory_iterator" itr))
                (when (op "!=" ec (make "std::error_code")) (ret nil))
                (ret (op "==" itr (make "directory_iterator"))))
              (let ((sz ("file_size" p ec)))
                (declare (type "uintmax_t" sz))
                (when (op "!=" ec (make "std::error_code")) (ret nil))
                (ret (op "==" sz 0))))))
      (:function "last_write_time" ((p (:ref (:const "path")))) "file_time_type"
        (:clause "[fs.op.last.write.time]" :refused "system: the file system"))
      (:function "last_write_time" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "file_time_type"
        (:clause "[fs.op.last.write.time]" :noexcept t :refused "system: the file system"))
      (:function "last_write_time" ((p (:ref (:const "path"))) (new_time "file_time_type")) :void
        (:clause "[fs.op.last.write.time]" :refused "system: the file system"))
      (:function "last_write_time" ((p (:ref (:const "path"))) (new_time "file_time_type") (ec (:ref "error_code")))
               :void
        (:clause "[fs.op.last.write.time]" :noexcept t :refused "system: the file system"))
      (:function "permissions" ((p (:ref (:const "path"))) (prms "perms") (opts "perm_options" :default
            "perm_options::replace")) :void
        (:clause "[fs.op.permissions]" :refused "system: the file system"))
      (:function "permissions" ((p (:ref (:const "path"))) (prms "perms") (ec (:ref "error_code"))) :void
        (:clause "[fs.op.permissions]" :noexcept t :refused "system: the file system"))
      (:function "permissions" ((p (:ref (:const "path"))) (prms "perms") (opts "perm_options") (ec (:ref
            "error_code"))) :void
        (:clause "[fs.op.permissions]" :refused "system: the file system"))
      (:function "proximate" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.proximate]")
        (ret ("proximate" p ("current_path" ec) ec)))
      (:function "proximate" ((p (:ref (:const "path"))) (base (:ref (:const "path")) :default ("current_path"))) "path"
        (:clause "[fs.op.proximate]")
        (ret (mcall ("weakly_canonical" p) "lexically_proximate" ("weakly_canonical" base))))
      (:function "proximate" ((p (:ref (:const "path"))) (base (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.proximate]")
        (ret (mcall ("weakly_canonical" p ec) "lexically_proximate" ("weakly_canonical" base ec))))
      (:function "read_symlink" ((p (:ref (:const "path")))) "path"
        (:clause "[fs.op.read.symlink]" :refused "system: the file system"))
      (:function "read_symlink" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.read.symlink]" :refused "system: the file system"))
      (:function "relative" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.relative]")
        (ret ("relative" p ("current_path" ec) ec)))
      (:function "relative" ((p (:ref (:const "path"))) (base (:ref (:const "path")) :default ("current_path"))) "path"
        (:clause "[fs.op.relative]")
        (ret (mcall ("weakly_canonical" p) "lexically_relative" ("weakly_canonical" base))))
      (:function "relative" ((p (:ref (:const "path"))) (base (:ref (:const "path"))) (ec (:ref "error_code"))) "path"
        (:clause "[fs.op.relative]")
        (ret (mcall ("weakly_canonical" p ec) "lexically_relative" ("weakly_canonical" base ec))))
      (:function "remove" ((p (:ref (:const "path")))) :bool
        (:clause "[fs.op.remove]" :refused "system: the file system"))
      (:function "remove" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) :bool
        (:clause "[fs.op.remove]" :noexcept t :refused "system: the file system"))
      (:function "remove_all" ((p (:ref (:const "path")))) "uintmax_t"
        (:clause "[fs.op.remove.all]" :refused "system: the file system"))
      (:function "remove_all" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "uintmax_t"
        (:clause "[fs.op.remove.all]" :refused "system: the file system"))
      (:function "rename" ((old_p (:ref (:const "path"))) (new_p (:ref (:const "path")))) :void
        (:clause "[fs.op.rename]" :refused "system: the file system"))
      (:function "rename" ((old_p (:ref (:const "path"))) (new_p (:ref (:const "path"))) (ec (:ref "error_code")))
               :void
        (:clause "[fs.op.rename]" :noexcept t :refused "system: the file system"))
      (:function "resize_file" ((p (:ref (:const "path"))) (size "uintmax_t")) :void
        (:clause "[fs.op.resize.file]" :refused "system: the file system"))
      (:function "resize_file" ((p (:ref (:const "path"))) (size "uintmax_t") (ec (:ref "error_code"))) :void
        (:clause "[fs.op.resize.file]" :noexcept t :refused "system: the file system"))
      (:function "space" ((p (:ref (:const "path")))) "space_info"
        (:clause "[fs.op.space]" :refused "system: the file system"))
      (:function "space" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "space_info"
        (:clause "[fs.op.space]" :noexcept t :refused "system: the file system"))
      (:function "status" ((p (:ref (:const "path")))) "file_status"
        (:clause "[fs.op.status]" :throws ("filesystem_error"))
        (let ((ec (make "std::error_code")))
          (declare (type "std::error_code" ec))
          (let ((result ("status" p ec)))
            (declare (type "file_status" result))
            (when (op "==" (mcall result "type") "file_type::none")
              (throw (make "filesystem_error" (make "std::string" (text "status")) p ec)))
            (ret result))))
      (:function "status" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "file_status"
        (:clause "[fs.op.status]" :noexcept t :refused "system: the file system"))
      (:function "symlink_status" ((p (:ref (:const "path")))) "file_status"
        (:clause "[fs.op.symlink.status]" :throws ("filesystem_error"))
        (let ((ec (make "std::error_code")))
          (declare (type "std::error_code" ec))
          (let ((result ("symlink_status" p ec)))
            (declare (type "file_status" result))
            (when (op "==" (mcall result "type") "file_type::none")
              (throw (make "filesystem_error" (make "std::string" (text "symlink_status")) p ec)))
            (ret result))))
      (:function "symlink_status" ((p (:ref (:const "path"))) (ec (:ref "error_code"))) "file_status"
        (:clause "[fs.op.symlink.status]" :noexcept t :refused "system: the file system"))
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
         (:ctor ((x (:ref (:const "directory_entry")))) (:defaulted t))
         (:ctor ((x (:rref "directory_entry"))) (:noexcept t :defaulted t))
         (:ctor ((p (:ref (:const "filesystem::path"))) (ec (:ref "error_code"))) ()
           (:init ("path_" p))
           (mcall this "refresh" ec))
         (:dtor (:defaulted t))
         (:method "operator=" ((x (:ref (:const "directory_entry")))) (:ref "directory_entry") (:defaulted t))
         (:method "operator=" ((x (:rref "directory_entry"))) (:ref "directory_entry") (:noexcept t :defaulted t))
         (:method "assign" ((p (:ref (:const "filesystem::path"))) (ec (:ref "error_code"))) :void ()
           (op "=" (@ "path_") p)
           (mcall this "refresh" ec))
         (:method "replace_filename" ((p (:ref (:const "filesystem::path"))) (ec (:ref "error_code"))) :void ()
           (mcall (@ "path_") "replace_filename" p)
           (mcall this "refresh" ec))
         (:method "refresh" ((ec (:ref "error_code"))) :void (:noexcept t :refused
               "system: read the file's attributes"))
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
         (:method "exists" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::exists" (mcall this "status" ec))))
         (:method "is_block_file" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::is_block_file" (mcall this "status" ec))))
         (:method "is_character_file" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::is_character_file" (mcall this "status" ec))))
         (:method "is_directory" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::is_directory" (mcall this "status" ec))))
         (:method "is_fifo" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::is_fifo" (mcall this "status" ec))))
         (:method "is_other" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::is_other" (mcall this "status" ec))))
         (:method "is_regular_file" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::is_regular_file" (mcall this "status" ec))))
         (:method "is_socket" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::is_socket" (mcall this "status" ec))))
         (:method "is_symlink" ((ec (:ref "error_code"))) :bool (:const t :noexcept t)
           (ret ("filesystem::is_symlink" (mcall this "symlink_status" ec))))
         (:method "file_size" ((ec (:ref "error_code"))) "uintmax_t" (:const t :noexcept t :refused
               "system: the file's attributes"))
         (:method "hard_link_count" ((ec (:ref "error_code"))) "uintmax_t" (:const t :noexcept t :refused
               "system: the file's attributes"))
         (:method "last_write_time" ((ec (:ref "error_code"))) "file_time_type" (:const t :noexcept t :refused
               "system: the file's attributes"))
         (:method "status" ((ec (:ref "error_code"))) "file_status" (:const t :noexcept t :refused
               "system: the file's attributes"))
         (:method "symlink_status" ((ec (:ref "error_code"))) "file_status" (:const t :noexcept t :refused
               "system: the file's attributes"))
         (:method "operator==" ((rhs (:ref (:const "directory_entry")))) :bool (:const t
                  :noexcept t) (ret (op "==" (@ "path_") (field rhs "path_"))))
         (:method "operator<=>" ((rhs (:ref (:const "directory_entry")))) "std::strong_ordering" (:const t
                  :noexcept t) (ret (op "<=>" (@ "path_") (field rhs "path_"))))
         (:friend (:function "operator<<" ((os (:ref ("basic_ostream" charT traits)))
                                           (d (:ref (:const "directory_entry"))))
                    (:ref ("basic_ostream" charT traits))
                    (:template ((:type charT) (:type traits)))
                    (op "<<" os (mcall d "path"))
                    (ret os))))
        (:private
         (:field "path_" "filesystem::path")))
      (:class "directory_iterator" (:clause "[fs.class.directory.iterator]")
        (:public
         (:alias "iterator_category" () "input_iterator_tag")
         (:alias "value_type" () "directory_entry")
         (:alias "difference_type" () :ptrdiff)
         (:alias "pointer" () (:ptr (:const "directory_entry")))
         (:alias "reference" () (:ref (:const "directory_entry")))
         (:ctor () (:noexcept t :defaulted t))
         (:ctor ((p (:ref (:const "path")))) (:explicit t :refused "system: open the directory"))
         (:ctor ((p (:ref (:const "path"))) (options "directory_options")) (:refused "system: open the directory"))
         (:ctor ((p (:ref (:const "path"))) (ec (:ref "error_code"))) (:refused "system: open the directory"))
         (:ctor ((p (:ref (:const "path"))) (options "directory_options") (ec (:ref "error_code"))) (:refused
               "system: open the directory"))
         (:ctor ((rhs (:ref (:const "directory_iterator")))) (:refused "system: the walk's state"))
         (:ctor ((rhs (:rref "directory_iterator"))) (:noexcept t :refused "system: the walk's state"))
         (:dtor (:refused "system: the walk's state"))
         (:method "operator=" ((rhs (:ref (:const "directory_iterator")))) (:ref "directory_iterator") (:refused
               "system: the walk's state"))
         (:method "operator=" ((rhs (:rref "directory_iterator"))) (:ref "directory_iterator") (:noexcept t :refused
               "system: the walk's state"))
         (:method "increment" ((ec (:ref "error_code"))) (:ref "directory_iterator") (:refused
               "system: read the next entry"))
         (:method "operator==" ((s "default_sentinel_t")) :bool (:const t :noexcept t)
           (ret (op "==" (deref this) (make "directory_iterator"))))
         (:method "operator*" () (:ref (:const "directory_entry")) (:const t :refused "system: the walk's state"))
         (:method "operator->" () (:ptr (:const "directory_entry")) (:const t) (ret ("addressof" (op "*"
                  (deref this)))))
         (:method "operator++" () (:ref "directory_iterator") (:refused "system: read the next entry"))
)
        (:private
         (:field "entry_" "directory_entry")))
      (:function "begin" ((iter "directory_iterator")) "directory_iterator"
               (:clause "[fs.dir.itr.nonmembers]" :noexcept t) (ret iter))
      (:function "end" ((iter "directory_iterator")) "directory_iterator"
               (:clause "[fs.dir.itr.nonmembers]" :noexcept t)
        (ret (make "directory_iterator")))
      (:class "recursive_directory_iterator" (:clause "[fs.class.rec.dir.itr]")
        (:public
         (:alias "iterator_category" () "input_iterator_tag")
         (:alias "value_type" () "directory_entry")
         (:alias "difference_type" () :ptrdiff)
         (:alias "pointer" () (:ptr (:const "directory_entry")))
         (:alias "reference" () (:ref (:const "directory_entry")))
         (:ctor () (:noexcept t :defaulted t))
         (:ctor ((p (:ref (:const "path")))) (:explicit t :refused "system: open the directory"))
         (:ctor ((p (:ref (:const "path"))) (options "directory_options")) (:refused "system: open the directory"))
         (:ctor ((p (:ref (:const "path"))) (options "directory_options") (ec (:ref "error_code"))) (:refused
               "system: open the directory"))
         (:ctor ((p (:ref (:const "path"))) (ec (:ref "error_code"))) (:refused "system: open the directory"))
         (:ctor ((rhs (:ref (:const "recursive_directory_iterator")))) (:refused "system: the walk's state"))
         (:ctor ((rhs (:rref "recursive_directory_iterator"))) (:noexcept t :refused "system: the walk's state"))
         (:dtor (:refused "system: the walk's state"))
         (:method "operator=" ((rhs (:ref (:const "recursive_directory_iterator")))) (:ref
               "recursive_directory_iterator") (:refused "system: the walk's state"))
         (:method "operator=" ((rhs (:rref "recursive_directory_iterator"))) (:ref "recursive_directory_iterator")
               (:noexcept t :refused "system: the walk's state"))
         (:method "increment" ((ec (:ref "error_code"))) (:ref "recursive_directory_iterator") (:refused
               "system: read the next entry"))
         (:method "operator==" ((s "default_sentinel_t")) :bool (:const t :noexcept t)
           (ret (op "==" (deref this) (make "recursive_directory_iterator"))))
         (:method "pop" ((ec (:ref "error_code"))) :void (:refused "system: leave a directory"))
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
               (:clause "[fs.rec.dir.itr.nonmembers]" :noexcept t) (ret iter))
      (:function "end" ((iter "recursive_directory_iterator")) "recursive_directory_iterator"
               (:clause "[fs.rec.dir.itr.nonmembers]" :noexcept t)
        (ret (make "recursive_directory_iterator")))
)
    (:namespace "ranges"
      (:variable "enable_borrowed_range" :bool (:clause "[fs.class.directory.iterator]" :specializes
            ("filesystem::directory_iterator")
                                       :constexpr t :inline t)
        t)
      (:variable "enable_borrowed_range" :bool (:clause "[fs.class.rec.dir.itr]" :specializes
            ("filesystem::recursive_directory_iterator")
                                       :constexpr t :inline t)
        t)
      (:variable "enable_view" :bool (:clause "[fs.class.directory.iterator]" :specializes
            ("filesystem::directory_iterator")
                                       :constexpr t :inline t)
        t)
      (:variable "enable_view" :bool (:clause "[fs.class.rec.dir.itr]" :specializes
            ("filesystem::recursive_directory_iterator")
                                       :constexpr t :inline t)
        t))
    (:class "hash" (:clause "[fs.path.hash]" :specializes ("filesystem::path") :key :struct)
      (:method "operator()" ((p (:ref (:const "filesystem::path")))) :size (:const t :noexcept t)
        (ret ("filesystem::hash_value" p))))))
