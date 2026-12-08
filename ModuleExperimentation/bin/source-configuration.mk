# Source file configuration
#

$(if $(verbose),$(info Reading $(bin)source-configuration.mk))

# Identifying source directories and source files.
# srcdirs: Resolved relative path of source directories if below CRDIR absolute otherwise, trailing / is removed.
MKTS_CXX_SUFFIXES ?= *.cc *.cxx *.cpp *.CPP *.c++ *.C

ifeq ($(strip $(SOURCES)),)
  # no sources entered
  ifeq ($(strip $(SRCDIRS)),)
    SRCDIRS = src
  endif

  srcdirs ::= $(call rel_path,$(CURDIR),1,$(SRCDIRS),Resolving SRCDIRS =)
  $(if $(not_silent_st),$(info Source directories resolved: '$(srcdirs)'.))
  ifneq ($(words $(SRCDIRS)),$(words $(sort $(srcdirs))))
    $(call error_col,Duplicates in resolved SRCDIRS: '$(srcdirs)')
  endif

  $(if $(verbose_st),$(info Source file search pattern MKTS_CXX_SUFFIXES = '$(MKTS_CXX_SUFFIXES)'))
  all_source_patterns ::= $(foreach dir,$(srcdirs),$(addprefix $(call prefix_dir,$(dir)),$(MKTS_CXX_SUFFIXES)))
  $(if $(verbose_st),$(info all_source_patterns = '$(all_source_patterns)'))

  sources ::= $(wildcard $(all_source_patterns))
  $(if $(not_silent_st),$(info Sources found: '$(sources)'))

else
  # sources are entered
  ifneq ($(strip $(SRCDIRS)),)
    $(if $(cleanup),,\
      $(call error_col,SRCDIRS and SOURCES are defined! One of SRCDIRS and SOURCES is sufficient))
  else
    sources ::= $(call rel_path,$(CURDIR),1,$(SOURCES),Resolving SOURCES =)
    $(if $(not_silent_st),$(info Source files resolved: '$(sources)'))
    ifneq ($(words $(SOURCES)),$(words $(sort $(sources))))
      $(if $(cleanup),,$(call error_col,Duplicate in resolved SOURCES: '$(sources)'))
    endif

    srcdirs ::= $(patsubst %/,%,$(sort $(dir $(sources))))
    $(if $(not_silent_st),$(info Source directories found: '$(srcdirs)'))

  endif
endif
$(if $(not_silent),$(info ))

srcdirs_ndot ::= $(strip $(filter-out .,$(srcdirs)))
$(if $(verbose_st),$(info srcdirs_ndot = '$(srcdirs_ndot)'))

# Filtering out the paths which are not below CURDIR.
not_below_curdir ::= $(strip $(foreach dir,$(srcdirs),$(filter ..%,$(dir))))
$(if $(verbose_st),$(info not_below_curdir = '$(not_below_curdir)'))

# warn if not_below_curdir and (build eq . or mcache eq .)
# warn if not (all_below_curdir or (build neq . and mcache neq .))
all_src_below_curdir ::= $(if $(not_below_curdir),,1)
$(if $(or $(all_src_below_curdir),$(and $(call neq,$(build),.),$(call neq,$(mcache),.))),,\
  $(call warning_col,If sources are not below CURDIR$(comma) the usage of a dedicated build and module cache directory\
  is recommended!)\
)

# get_path_to_level_zero - Return the path n times $(name)/ where n is the number of leading .. components in $(path).
# assuming that .. components are only at the beginning of the path
# usage: $(call get_path_to_level_zero,path,name)
get_path_to_level_zero = $(let comp rest,$(subst /, ,$1),$\
  $(if $(call neq,..,$(comp)),,$2/$(if $(rest),$(call get_path_to_level_zero,$(rest),$2)))$\
)

# Determining the longest path of .. components in all source directories.
all_paths_to_level_zero ::= $(foreach dir,$(not_below_curdir),$(call get_path_to_level_zero,$(dir),z))
$(if $(verbose_st),$(info all_paths_to_level_zero = '$(all_paths_to_level_zero)'))
path_to_level_zero ::= $(lastword $(sort $(all_paths_to_level_zero)))
$(if $(verbose_st),$(info path_to_level_zero = '$(path_to_level_zero)'))

# Build Base Directory bbd
bbd_p ::= $(build_p)$(path_to_level_zero)
bbd_ndot ::= $(patsubst %/,%,$(bbd_p))
bbd ::= $(if $(bbd_ndot),$(bbd_ndot),.)
$(if $(not_silent_st),$(info Build Base Directory = '$(bbd)'))
$(if $(verbose_st),$(info bbd_ndot = '$(bbd_ndot)' bbd_p = '$(bbd_p)'))

# Module Cache Base Directory
ifneq ($(CXX_SIMPLE_MAPPING),)
  mcbd_p ::= $(mcache_p)$(path_to_level_zero)
  mcbd_ndot ::= $(patsubst %/,%,$(mcbd_p))
  mcbd ::= $(if $(mcbd_ndot),$(mcbd_ndot),.)
else
  mcbd_p ::= $(mcache_p)
  mcbd_ndot ::= $(mcache_ndot)
  mcbd ::= $(mcache)
endif
$(if $(not_silent_st),$(info Module Cache Base Directory = '$(mcbd)'))
$(if $(verbose_st),$(info mcbd_ndot = '$(mcbd_ndot)' mcbd_p = '$(mcbd_p)'))

# Identifying the list of build sub directories.
buildsub ::= $(srcdirs)
buildsub_ndot ::= $(srcdirs_ndot)
$(if $(verbose_st),$(info buildsub = '$(buildsub)' buildsub_ndot = '$(buildsub_ndot)'))

# Identifying the list of potential extra cmi sub directories.
ifneq ($(CXX_SIMPLE_MAPPING),)
  cmisub ::= $(buildsub)
  cmisub_ndot ::= $(buildsub_ndot)
else
  cmisub ::=
  cmisub_ndot ::=
endif
$(if $(verbose_st),$(info cmisub = '$(cmisub)' cmisub_ndot = '$(cmisub_ndot)'))

source-configuration = 1
