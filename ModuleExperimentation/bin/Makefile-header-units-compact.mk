# Makefile translates System Header Units and User Header Units compact version
#
# This script requires two variables with the list Header Unit list to translate
# CXX_SYSTEM_HEADER_UNITS and CXX_USER_HEADER_UNITS.
#
# Stage 0 checks for changes in the configuration and triggers a complete recompilation if necessary.
#
# Stage 1 determines the dependency tree for each header unit. A dependency file (build/(system|user)/*.dep) contains
# the (conventional) header dependency tree for a header unit. Target of the dependency tree is the
# dependency file itself. The dependency file for a header unit is generated with disabled auto inclusion.
#
# Stage 2a determines the original header file for each header unit based on the first rule of the depfile.
# Furthermore, the logical source name and the CIM filename are identified.
#
# Stage 2b generates the header map file (build/header-map.modm) with the structure that GCC requires.
#
# Stage 2c generates the modules database in makefile format in file build/header-units.m.dep
# (Variable CXX_KIND_UNIT_SRC_MOD_CMI_LIST)
#
# Stage 3 scans the header dependencies of a header unit (the first rule in the dependency file). If one dependency
# is a known target to in the header unit database, a rule with the dependend cmi file is added to the
# header module dependency file (build/(system/user)/%.2.dep).
#
# Stage 4 translates the header units to header CMI files. The Dependency File (build/(system|user)/%.dep)
# substitutes all header dependencies of the CMI file. The connection between a header unit and a CMI file
# cannot be identified through simple pattern replacement. Therefore, the rules are generated using the
# 'eval' function while iterating through the header database (CXX_KIND_UNIT_SRC_MOD_CMI_LIST).
#
# Stage 5 contributes the header module database to the the main makefile in make format in
# file build_p/header-map.m.dep (variable CXX_UNIT_CMI_LIST).
#
# Relative header file locations are considered relative to the current directory.
#
# Intermediate build artifacts are stored in directories 'build/system' and 'build/user'.
# The files 'header-units-list', 'header-units-config', 'header-map.modm' and 'header-map.m.dep' are stored in
# directory 'build'.

# Getting the path of this makefile.
this_makefile ::= $(lastword $(MAKEFILE_LIST))
bin ::= $(dir $(this_makefile))

# Prevent `make` from searching for an implicit rule for this file.
.PHONY : $(this_makefile)

# Check whether we need to be quiet.
single_make_options ::= $(firstword -$(MAKEFLAGS))
silent ::= $(findstring s,$(single_make_options))

$(if $(silent),,$(info )$(info **** $(if $(MAKE_RESTARTS),RESTART # $(MAKE_RESTARTS),START) $(this_makefile). ****))

# Include common functions and variables.
inclfile ::= $(bin)common-definitions.mk
include $(inclfile)
.PHONY : $(inclfile) # Prevent `make` from searching for an implicit rule for this file.
$(if $(common-definitions),,$(call error_col,$(red)$(inclfile) not included))

$(if $(verbose_st),$(info MAKEFLAGS='$(MAKEFLAGS)'$(nl)MAKECMDGOALS='$(MAKECMDGOALS)'))

# For all Cleanup Goals, no dependency files are included; consequently, no make restarts occur.
cleanup_goals = clean purge info

.PHONY : all depend $(cleanup_goals)

.DELETE_ON_ERROR:

# Placing the default goal first.
all :

# Checking the command line goals.
cleanup_goals = clean purge
goals ::= $(MAKECMDGOALS)
# The variable cleanup is also used to prevent re-starts in cleanup case.
cleanup ::= $(filter $(cleanup_goals),$(goals))
ifneq ($(cleanup),)
  ifneq (,$(filter-out $(cleanup_goals),$(goals)))
    $(call error_col,The goals '$(cleanup_goals)' must not be used in conjunction with other targets)
  endif
endif

$(if $(not_silent_st),$(info ))

# Reading configuration from project file and figure out bin directory, build directory and cache directory.
inclfile ::= $(bin)build-configuration.mk
include $(inclfile)
.PHONY : $(inclfile)
$(if $(build-configuration),,$(call error_col,$(inclfile) not included))

hcache_is_default ::=
ifeq ($(hcache),gcm.cache)
  hcache_is_default ::= 1
  $(call warning_col,The header cache is the default directory:\
    The cache directory is moved away to avoid auto import during dependency scan.)
endif

ifeq ($(hcache),.)
  $(call warning_col,Using the dot directory as header cache (CXX_HEADER_CACHE) is not recommended!)
endif

common_cache ::=
ifeq ($(mcache),$(hcache))
  common_cache ::= 1
endif

$(if $(not_silent),$(info ))

# Checking whether the configuration has changed.
ifndef MAKE_RESTARTS
  ifeq ($(cleanup),)

    # Checking for valid configuration.
    units ::= $(strip $(CXX_SYSTEM_HEADER_UNITS) $(CXX_USER_HEADER_UNITS))
    $(if $(cleanup),,\
      $(if $(units),,\
        $(call error_col,At least one header unit to translate is required!\
          (CXX_SYSTEM_HEADER_UNITS CXX_USER_HEADER_UNITS))\
      )\
    )

    ifneq ($(build),.)
      ifeq ($(wildcard $(build)),)
        $(call warning_col,Build directory '$(build)' does not exist. Creating dir.)
        temp ::= $(shell $(MKDIR) -v '$(build)')
        $(if $(not_silent),$(info $(temp)))
      endif
    endif

    # Delete the stored Header Units list if the list has changed at start up.
    # The file function avoids shell quoting issues. Write the temporary settings here and move in the recipe.
    # The variable 'units' is never empty, thus the comparison fails if '$(build_p)header-units-list' does not exist.
    old_units ::= $(file < $(build_p)header-units-list)
    ifneq ($(units),$(old_units))
      $(if $(not_silent),$(info !Header Units list has changed!))
      $(file > $(build_p)header-units-list~,$(units))
      temp ::= $(shell $(RM) -v '$(build_p)header-units-list')
      $(if $(not_silent),$(if $(strip $(temp)),$(info $(temp))))
    else
      $(if $(not_silent),$(info No changes in Header Units list.))
    endif
    $(if $(not_silent),$(info Registered System Header Units: $(CXX_SYSTEM_HEADER_UNITS)))
    $(if $(not_silent),$(info Registered User Header Units  : $(CXX_USER_HEADER_UNITS)))

    # Delete the stored configuration file if the configuration has changed at start up.
    # The variable 'my_config' is never empty, thus the comparison fails if '$(build_p)header-units-list' does not exist.
    my_config ::= '$(CXXFLAGS) $(CPPFLAGS) $(TARGET_ARCH)'
    old_my_config ::= $(file < $(build_p)header-units-config)
    ifneq ($(my_config),$(old_my_config))
      $(if $(not_silent),$(info !Header Units configuration has changed!))
      $(file > $(build_p)header-units-config~,$(my_config)) # file function avoids shell quoting issues
      temp ::= $(shell $(RM) -v '$(build_p)header-units-config')
      $(if $(not_silent),$(if $(strip $(temp)),$(info $(temp))))
    else
      $(if $(not_silent),$(info No changes in Header Units configuration.))
    endif
    $(if $(not_silent),$(info ))

  endif
endif

# Determining derived variables.
depfiles_sys ::= $(addprefix $(build_p)system/,$(addsuffix .dep,$(CXX_SYSTEM_HEADER_UNITS)))
depfiles_user ::= $(addprefix $(build_p)user/,$(addsuffix .dep,$(CXX_USER_HEADER_UNITS)))
depfiles_m_sys ::= $(addprefix $(build_p)system/,$(addsuffix .2.dep,$(CXX_SYSTEM_HEADER_UNITS)))
depfiles_m_user ::= $(addprefix $(build_p)user/,$(addsuffix .2.dep,$(CXX_USER_HEADER_UNITS)))
$(if $(verbose_st),$(info depfiles_sys='$(depfiles_sys)'$(nl)depfiles_user='$(depfiles_user)'))
$(if $(verbose_st),$(info depfiles_m_sys='$(depfiles_m_sys)'$(nl)depfiles_m_user='$(depfiles_m_user)'))

# This compiler options make the cmi inclusion verbose.
infoflags ::= $(if $(verbose_st),-flang-info-include-translate -flang-info-module-cmi)

# The build configuration is now known, we can implement the all target.
all : $(build_p)header-map.m.dep

# Including information about source names and module database.
CXX_KIND_UNIT_SRC_MOD_CMI_LIST ::=
ifeq ($(cleanup),)
  include $(build_p)header-units.m.dep
endif

# Macro pp_list pretty prints the content of CXX_KIND_UNIT_SRC_MOD_CMI_LIST.
ifneq ($(verbose),)
  pp_list = $(foreach var,$1,$(tab)$(var)$(nl))
  $(info $(nl)CXX_KIND_UNIT_SRC_MOD_CMI_LIST =$(nl)$(call pp_list,$(CXX_KIND_UNIT_SRC_MOD_CMI_LIST)))
endif

# Evaluating the information from CXX_KIND_UNIT_SRC_MOD_CMI_LIST and generate the CMI files list.
cmifiles ::=
ifeq ($(strip $(CXX_KIND_UNIT_SRC_MOD_CMI_LIST)),)
  $(if $(verbose),$(info No header database!))
else
  $(foreach line,$(CXX_KIND_UNIT_SRC_MOD_CMI_LIST),\
    $(let kind unit src mod cmi,$(subst ;, ,$(line)),\
      $(eval cmifiles += $$(cmi))\
    )\
  )
  $(if $(verbose),$(info cmifiles = '$(cmifiles)'$(nl)))
endif

# Stage 5: Make the header module database file to be used by the main script.
$(build_p)header-map.m.dep : $(cmifiles) | $(build_ndot)
	$(due_to)
	$(bin)map2make.sh -o '$@' -n CXX_UNIT_CMI_LIST '$(build_p)header-map.modm'
	$(call echo_i,Header Units translation complete.)
	$(spacer)

# Stage 4: CMI file generation:
# Automatic header inclusion is effective since make maintains the the order of depended builds.

# The mapper option for cmi file generation.
hmap_opt ::= $(if $(hcache_is_default),,-fmodule-mapper='$(build_p)header-map.modm')

hmap_dep ::= $(if $(hcache_is_default),,$(build_p)header-map.modm)

# The rule template for unit cmi file targets.
# (The directory of a CMI file is never the dot directory, so we can use the directory in the Order Only
# Prerequisite without a dot check.)
define cmi_file_rule
  $(if $(verbose),$(info Header Unit Rule$(nl)$(tab)$(cmi) : $(src) $(build_p)$(kind)/$(unit).dep $(hmap_dep) | $(patsubst %/,%,$(dir $(cmi)))))

  $$(cmi) : my_unit ::= $$(unit)
  $$(cmi) : $$(src) $$(build_p)$$(kind)/$$(unit).dep | $$(patsubst %/,%,$$(dir $$(cmi)))
	$$(due_to)
	$$(CXX) -x c++-$(kind)-header '$$(my_unit)' -c $$(hmap_opt) $$(CXXFLAGS) $$(CPPFLAGS) $$(TARGET_ARCH) $$(infoflags)
	$(spacer)
endef

# Evaluating the information from CXX_KIND_UNIT_SRC_MOD_CMI_LIST and generate the rules for unit cmi files.
ifeq ($(strip $(CXX_KIND_UNIT_SRC_MOD_CMI_LIST)),)
  $(if $(verbose),$(info No header database!))
else
  $(foreach line,$(CXX_KIND_UNIT_SRC_MOD_CMI_LIST),\
    $(let kind unit src mod cmi,$(subst ;, ,$(line)),\
      $(eval $(cmi_file_rule))\
    )\
  )
endif

# Stage 3: Generate the module depfiles (%.2.dep).
$(depfiles_m_sys) : $(build_p)system/%.2.dep : $(build_p)system/%.dep $(build_p)header-map.modm
	$(due_to)
	$(bin)header-dep.sh -p '$(build_p)header-map.modm' '$<' $(CURDIR) '$@'
	$(spacer)

$(depfiles_m_user) : $(build_p)user/%.2.dep : $(build_p)user/%.dep $(build_p)header-map.modm
	$(due_to)
	$(bin)header-dep.sh -p '$(build_p)header-map.modm' '$<' $(CURDIR) '$@'
	$(spacer)

# The depfile generation (stage 1) uses the default module mapper.
# If the header cache differs from 'gcm.cache', auto header inclusion is effectively disabled.
# The default header cache directory is moved away during dependency scan.

# Macro to move away the default cache directory.
hide_cache = if [ -d 'gcm.cache' ]; then \
  mv -T $(verbose) 'gcm.cache' 'gcm.cache.hidden' || :; \
fi
# The move may fail for some jobs if parallel execution is enabled. Move is an atomic operation if source
# and destination are in the same file system.

# Macro to restore the default cache directory.
restore_cache =	if [ -d 'gcm.cache.hidden' ]; then \
  if [ -d 'gcm.cache' ]; then \
    echo 'ERROR: Something went wrong! Try make header-clean' >&2; false; \
  else \
    mv -T $(verbose) 'gcm.cache.hidden' 'gcm.cache'; \
  fi \
fi

# Stage 2a & 2b 2c: Generate header unit database (header-units.m.dep) and the map file (header-map.modm).
# header-map.modm is updated only if the content has changed.
$(build_p)header-map.modm $(build_p)header-units.m.dep &: $(depfiles_sys) $(depfiles_user)
	$(due_to)
	$(bin)header-map.sh '$(build_p)header-map.modm' '$(build_p)header-units.m.dep' $(CURDIR) '$(build_p)system' '$(build_p)user' '.dep' '$(hcache)' '.gcm' $(foreach x,$^,'$(x)')
# Restore the cache directory.
	$(if $(hcache_is_default),$(ec)$(restore_cache))
	$(spacer)

# Stage 1: Generate the depfiles (build/(system|user)/*.dep).
# depfile rules -The Order Only Prerequisites for the directories require secondary expansion
# and follow near makefile end.
$(depfiles_sys) : $(build_p)system/%.dep : $(build_p)header-config-change-done
	$(due_to)
# Move away the default cache.
	$(if $(hcache_is_default),$(ec)$(hide_cache))
	$(CXX) -x c++-system-header '$*' -c -M -MF '$@' -MQ '$@' -MP -Mno-modules $(CXXFLAGS) $(CPPFLAGS) $(TARGET_ARCH) $(infoflags)
	$(spacer)

$(depfiles_user) : $(build_p)user/%.dep : $(build_p)header-config-change-done
	$(due_to)
	$(if $(hcache_is_default),$(ec)$(hide_cache))
	$(CXX) -x c++-user-header '$*' -c -M -MF '$@' -MQ '$@' -MP -Mno-modules $(CXXFLAGS) $(CPPFLAGS) $(TARGET_ARCH) $(infoflags)
	$(spacer)

# Stage 0:
# A missing file triggers this rule and forces a complete re-build.
$(build_p)header-units-list : | $(build_ndot)
	$(due_to)
	mv $(verbose) '$(build_p)header-units-list~' '$@'
	$(spacer)

# A missing file triggers this rule and forces a complete re-build.
$(build_p)header-units-config : | $(build_ndot)
	$(due_to)
	mv $(verbose) '$(build_p)header-units-config~' '$@'
	$(spacer)

# If a configuration change was encountered clean the header cache.
$(build_p)header-config-change-done : $(build_p)header-units-list $(build_p)header-units-config
	$(due_to)
# See comments in target clean.
	$(cmi_file_deletion)
	touch '$@'
	$(spacer)

# Including the generated dependency and module depenedency rules.
ifeq ($(cleanup),)
  include $(depfiles_sys) $(depfiles_user)
  include $(depfiles_m_sys) $(depfiles_m_user)
endif

# The canned recipe 'cmi_file_deletion' deletes all CMI files in sub directories of hcache.
cmi_file_deletion = shopt -s globstar; $(RM) $(verbose) '$(hcache_p)'**/*.gcm
# Cleanup rules:
clean :
	$(call echo_i,Clean header units ...)
	$(RM) $(verbose) '$(build_p)header-map.m.dep'
# Header cleanup deletes CMI files in sub directories of the header cache. In case of Simple Mapping and Common Cache,
# module cmi files may be also affected. This should not be a problem since a header cleanup always implies a
# module cleanup.
	$(cmi_file_deletion)
	$(RM) -r $(verbose) '$(build_p)user/'* '$(build_p)system/'*
	$(RM) $(verbose) '$(build_p)header-map.modm' '$(build_p)header-units.m.dep' '$(build_p)header-config-change-done'
	$(RMDIR) $(verbose) 'gcm.cache.hidden'
	$(spacer)

purge : clean
	$(call echo_i,Purge header units...)
	$(RMDIR) $(verbose) '$(build_p)user' '$(build_p)system'
ifeq ($(common_cache),)
	$(RMDIR) $(verbose) '$(hcache_ndot)'
endif
	$(RM) $(verbose) '$(build_p)header-units-config' '$(build_p)header-units-config~'
	$(RM) $(verbose) '$(build_p)header-units-list' '$(build_p)header-units-list~'
	$(spacer)

$(if $(verbose),$(info ))

.SECONDEXPANSION :

# Appending the Order Only Prerequisites for the buil dfile directories.
# The infofiles are never in . dir, thus the variable $(@D) can be used as is.
$(depfiles_sys) : | $$(@D)
$(depfiles_user) : | $$(@D)

# Creating rules for all 'depfiles' directories:
all_build_dirs ::= $(sort $(dir $(depfiles_sys) $(depfiles_user)))
$(if $(verbose_st),$(info all_build_dirs = $(all_build_dirs)))
# Note: All components in 'all_build_dirs' are with trailing slash.

# Getting the unique list of directory parts with trailing slash removed.
all_build_dir_parts ::= $(patsubst %/,%,$(sort $(foreach path,$(all_build_dirs),$(call all_dirs,$(path)))))
$(if $(verbose_st),$(info all_build_dir_parts = '$(all_build_dir_parts)'))

$(all_build_dir_parts) : % : | $$(@D)
	$(run_tgt)
	$(MKDIR) $(verbose) '$@'
	$(spacer)

# Creating rules for all CMI file directories.
all_cmi_dirs ::= $(sort $(dir $(cmifiles)))
$(if $(verbose_st),$(info all_cmi_dirs = '$(all_cmi_dirs)'))
# Note: All components in 'all_cmi_dirs' are with trailing slash.

# Getting the unique list of directory parts with trailing slash removed.
all_cmi_dir_parts ::= $(patsubst %/,%,$(sort $(foreach path,$(all_cmi_dirs),$(call all_dirs,$(path)))))
$(if $(verbose_st),$(info all_cmi_dir_parts = '$(all_cmi_dir_parts)'))

$(all_cmi_dir_parts) : % : | $$(@D)
	$(run_tgt)
# MKDIR may fail to create the dot components of the cmi file name!
	-$(MKDIR) $(verbose) '$@'
	$(spacer)

$(if $(not_silent),$(info **** END reading makefile $(this_makefile). ****$(nl)))
