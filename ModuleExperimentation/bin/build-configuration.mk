# This makefile includes the project configuration and figures out build directory and cache directory.
#
# required functions: warning_col, error_col, bin, rel_path, prefix_dir
#
# provided variables:
#
# build, mcache, hcache:
# resolved relative path to CURDIR; trailing / is removed
#
# build_p and mcache_p hcache_p:
# directory prefix ending with slash, empty if curdir
#
# build_ndot, mcache_ndot hcache_ndot:
# directory, empty if dot dir
#
# request_header_translation: 1 if header translation is requested, empty otherwise
#
# ext_modmap_list: The list with names of existing mapping files for external module CMI files.
#
# user_mapping: 1 if we use a non default module mapping?
#

$(if $(verbose),$(info Reading $(bin)build-configuration.mk))

# read configuration from project file
MKTS_MAKEFILE_DEFS ?= project.mk
-include $(MKTS_MAKEFILE_DEFS)
.PHONY : $(MKTS_MAKEFILE_DEFS)
$(if $(filter $(MKTS_MAKEFILE_DEFS),$(lastword $(MAKEFILE_LIST))),\
  $(if $(not_silent_st),$(info Using project configuration '$(MKTS_MAKEFILE_DEFS)'))\
,\
  $(if $(not_silent_st),$(info Using default configuration.))\
)

# Is header translation required?
ifneq ($(strip $(CXX_SYSTEM_HEADER_UNITS) $(CXX_USER_HEADER_UNITS)),)
  request_header_translation = 1
  $(if $(not_silent_st),$(info Header translation required.))
else
  request_header_translation =
  $(if $(verbose_st),$(info No header unit translation required.))
endif

# Identifying build directory and module cache directory.
BUILDDIR ?= build
CXX_MODULE_CACHE ?= gcm.cache
CXX_HEADER_CACHE ?= gcm.hcache

# All build directories must be reside below CURDIR and must be non empty.
temp ::= $(BUILDDIR) $(CXX_MODULE_CACHE) $(CXX_HEADER_CACHE)
ifneq ($(words $(temp)),3)
  $(call error_col,Enter one valid value for BUILDDIR$(comma) CXX_MODULE_CACHE and CXX_HEADER_CACHE! '$(temp)')
endif

# Resolve all directories and start sub-shell only once.
temp2 ::= $(call rel_path,$(CURDIR),,$(temp),Resolving BUILDDIR CXX_MODULE_CACHE CXX_HEADER_CACHE)

build ::= $(word 1,$(temp2))
mcache ::= $(word 2,$(temp2))
hcache ::= $(word 3,$(temp2))

$(if $(not_silent_st),$(info Build directory = '$(build)'$(nl)Module cache directory '$(mcache)'))
$(if $(or $(request_header_translation),$(verbose)),\
  $(if $(not_silent_st),$(info Header cache directory '$(hcache)'))\
)

$(foreach type,build mcache hcache,\
  $(if $(patsubst ..%,,$($(type))),,$(call error_col,$(type) must reside below CURDIR! $(type) = '$($(type))'))\
)

build_p ::= $(call prefix_dir,$(build))
mcache_p ::= $(call prefix_dir,$(mcache))
hcache_p ::= $(call prefix_dir,$(hcache))

$(if $(verbose_st),$(info build_p = '$(build_p)' mcache_p = '$(mcache_p)' hcache_p = '$(hcache_p)'))

build_ndot ::= $(filter-out .,$(build))
mcache_ndot ::= $(filter-out .,$(mcache))
hcache_ndot ::= $(filter-out .,$(hcache))
$(if $(verbose_st),$(info build_ndot = '$(build_ndot)' mcache_ndot = '$(mcache_ndot)' hcache_ndot = '$(hcache_ndot)'))

user_mapping ::= $(if $(subst gcm.cache,,$(mcache)),1,$(if $(CXX_SIMPLE_MAPPING),1))
ifneq ($(request_header_translation),)
  ifneq ($(mcache),$(hcache))
    user_mapping ::= 1
  endif
endif

ext_modmap_list ::=
ifneq ($(strip $(CXX_EXT_MODMAP_LIST)),)
  ext_modmap_list ::= $(wildcard $(CXX_EXT_MODMAP_LIST))
  ifneq ($(ext_modmap_list),)
    user_mapping ::= 1
    $(if $(not_silent_st),$(info Using external module mapping files: $(ext_modmap_list).))
  endif
endif

# Non empty variable user_mapping indicates the need to use a user module mapper, not the default mapper.
ifeq ($(user_mapping),)
  $(if $(not_silent_st),$(info Using default module mapping. ('$(mcache)')))
else
  $(if $(not_silent_st),\
    $(info Using user module mapping in cache directory '$(mcache)'\
    $(nl)Kind (standart/simple) of module mapping : $(if $(CXX_SIMPLE_MAPPING),simple,standart))\
  )
endif

# checking cache directory
ifneq ($(CXX_SIMPLE_MAPPING),)
  $(if $(and $(mcache_p),$(build_p)),,$(call error_col,If simple mapping is used$(comma) build directory and module cache\
                                     directory must not be the dot directory!\
                                     see: <https://savannah.gnu.org/bugs/?68714>))
endif

build-configuration = 1
