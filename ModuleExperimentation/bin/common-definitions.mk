# Common function and variable definitions
#
# required variable: bin, silent, single_make_options
#
# provided colored functiond:
# warning_col, error_col
#
# provided generic variables:
# nl, empty, tab, space
#
# provided control variables:
# verbose, not_silent, keep_going
#
# provided macros for recipes:
# spacer, echo_i, ec
#
# provided generic functions:
# neq
#
# provided path manipulation functions:
# rel_path, prefix_dir, suffix_dir, cat_dir, all_dirs
#
# provided command variables:
# SHELL, .SHELLFLAGS, RMDIR, MKDIR, RM
#

not_silent ::= $(if $(silent),,1)

# The output is verbose (debug level) if not silent and variable VERBOSE is non-empty.
verbose =
ifneq ($(strip $(VERBOSE)),)
  verbose = $(if $(not_silent),-v)
endif

ifndef MAKE_RESTARTS
  not_silent_st ::= $(not_silent)
  verbose_st ::= $(verbose)
  not_silent_rst ::=
  verbose_rst ::=
else
  not_silent_st ::=
  verbose_st ::=
  not_silent_rst ::= $(not_silent)
  verbose_rst ::= $(verbose)
endif

$(if $(verbose),$(info Reading $(bin)common-definitions.mk))

# Global settings...
SHELL = /bin/bash
.SHELLFLAGS ::= -ec -O nullglob
RMDIR = rm -rf
MKDIR = mkdir
RM = rm -f
# Removing all the built-in pattern rules.
MAKEFLAGS += -r

# Defining some variables to hide special chars.
define nl


endef
empty =
tab ::= $(empty)	$(empty)
space ::= $(empty) $(empty)
comma = ,

# More globally used variables...
red =
yel =
res =
ifneq ($(MAKE_TERMERR),)
  red = [91m
  yel = [93m
  res = [0m
endif

# Colored warning an error:
warning_col = $(warning $(yel)WARNING: $1$(res))
error_col = $(error $(red)ERROR: $1$(res))

# Checking GNU make version.
min_make_version = 4.4.1
ifeq ($(origin MAKE_VERSION),undefined)
  $(call warning_col,This is not GNU Make.)
else ifneq ($(min_make_version),$(firstword $(sort $(MAKE_VERSION) $(min_make_version))))
  $(call warning_col,Required make version is $(min_make_version) or higher but version is $(MAKE_VERSION).)
endif

# spacer - Print a newline in recipes.
spacer = @echo

# echo_i - Print info level information in recipes.
echo_i = @echo '$1'

# ec - Control the echo in recipes. Enable echo in verbose mode.
ec =

# Adjustment of the display macros depending on the verbosity.
ifeq ($(verbose),)
  ec = @
endif
ifneq ($(silent),)
  echo_i =
  spacer =
endif

# Macros to display information about the running recipe.
ifeq ($(silent),)
  due_to = @echo 'Run target '\''$@'\'' due to $?'
  run_tgt = @echo 'Run target '\''$@'\'
else
  due_to =
  run_tgt =
endif

# Determine variable keep_going.
keep_going =
ifeq (k,$(findstring k,$(single_make_options)))
  keep_going = 1
endif

# neq - The function expands to non-empty string if param1 and param2 are not equal or to the empty string otherwise.
# call neq,param1,param2
neq = $(or $(subst $2,,$1),$(subst $1,,$2))

# rel_path - The function expands to a canonical relative path.
# Parameters:
# 1 - Base directory
# 2 - Must exist
# 3 - File list
# 4 - Error message
rel_path = $(shell realpath --relative-to='$1' $(if $2,-e,-m) $(foreach x,$3,'$x'))$\
  $(if $(subst 0,,$(.SHELLSTATUS)),$(error $(red)ERROR: realpath returns failure '$(.SHELLSTATUS)' - $4 $3$(res)))

# prefix_dir - The function returns the empty string if input is dot and returns dir/ otherwise.
# usage: $(call prefix_dir,dir)
prefix_dir = $(if $(call neq,.,$1),$1/)

# suffix_dir - The function returns the empty string if input is dot and returns /dir otherwise.
# usage: $(call suffix_dir,dir)
suffix_dir = $(if $(call neq,.,$1),/$1)

# cat_dir - The function concatenates two directory components and discards all dot directory components.
# usage: $(call cat_dir,dir1,dir2)
cat_dir = $(if $(call neq,.,$1),$\
  $(if $(call neq,.,$2),$1/$2,$1)$\
,$\
  $(if $(call neq,.,$2),$2)$\
)

# all_dirs - The function expands to the list of all (parent) directories of a path including the last slash.
# If path does not end with /, the last component is considered a file object.
# The last dot path is not reported.
# usage: $(call parent_dirs,path)
all_dirs = $(let dd,$(dir $1),$\
  $(if $(subst ./,,$(dd)),$\
    $(dd) $(call all_dirs,$(patsubst %/,%,$(dd)))$\
  )$\
)

# sq - Apply single quotes to the elements of a list.
sq = $(foreach x,$1,'$x')

common-definitions = 1
