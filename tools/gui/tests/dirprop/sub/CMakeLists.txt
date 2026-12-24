# SPDX-License-Identifier: GPL-3.0-or-later
get_directory_property(a COMPILE_OPTIONS)
show("inherited" "${a}")
add_compile_options(-Wsub)
