# The projects with C++ modules using secondary expansion
# see: Skeleton-Makefile2sec-auto.mk

# The makefile implements 2 custom module mappings:
#    If CXX_SIMPLE_MAPPING is undefined the name of the cmi file is         modulecache/<modulname>.gcm
#    If CXX_SIMPLE_MAPPING has a nonempty value the name of the cmi file is modulecache/<sourcefile>.gcm

# With CXX_SIMPLE_MAPPING=1:
# Problem with grouped pattern rule dependency propagation. (delete src1.o src2.o)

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
$(if $(common-definitions),,$(call error_col,$(inclfile) not included))

$(if $(verbose_st),$(info MAKEFLAGS='$(MAKEFLAGS)'$(nl)MAKECMDGOALS='$(MAKECMDGOALS)'))

# For all Cleanup Goals, no dependency files are included; consequently, no make restarts occur.
cleanup_goals = clean purge info

.PHONY : all depend $(cleanup_goals)

.DELETE_ON_ERROR:

# Placing the default goal first.
all :

# Checking the command line goals.
goals ::= $(MAKECMDGOALS)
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

# Module to CMI file mapper function for standard mapping - expands to the cmi file name.
# Input: 1 - Module Name
mmap = $(mcache_p)$(subst :,-,$1).gcm

# Function 'get_cmi_name' expands to the CMI file name for project modules.
# Input: 1 - module name
#        2 - source file name
ifeq ($(CXX_SIMPLE_MAPPING),)
  get_cmi_name = $(call mmap,$1)
else
  get_cmi_name = $(mcbd_p)$2.gcm
endif

# If the final target name is not given, the target name is last path component from the current project directory.
TARGET ?= $(lastword $(subst /, ,$(CURDIR)))
$(if $(not_silent_st),$(info Build target '$(build_p)$(TARGET)'$(nl)))

# Figuring out source files and directories.
inclfile ::= $(bin)source-configuration.mk
include $(inclfile)
.PHONY : $(inclfile)
$(if $(source-configuration),,$(call error_col,$(inclfile) not included))
$(if $(not_silent),$(info ))

# Determining derived variables.
objects ::= $(addprefix $(bbd_p),$(addsuffix .o,$(sources)))
depfiles ::= $(addprefix $(bbd_p),$(addsuffix .dep,$(sources)))
$(if $(verbose),$(info objects = '$(objects)'$(nl)depfiles = '$(depfiles)'))

# This compiler options make the cmi inclusion verbose.
infoflags ::= $(if $(verbose),-flang-info-include-translate -flang-info-module-cmi)

# The target is now known, we can implement the all target.
all : $(build_p)$(TARGET)

# Finally link all together.
$(build_p)$(TARGET) : $(objects) | $(build_ndot)
	$(due_to)
	$(CXX) -o '$@' $(call sq,$(objects)) $(CXXFLAGS) $(CPPFLAGS) $(LDFLAGS) $(TARGET_ARCH)
	$(call echo_i,All done.)
	$(spacer)

# To avoid unnecessary expansion, place auxiliary rules before .SECONDEXPANSION.
# The (command line) goal 'depend' updates all dependency files.
depend : $(depfiles)
	$(call echo_i,Dependency files are up to date.)
	$(spacer)

# The info target makes the printouts only. No depfiles are updated.
info : ;

# Generating the module database for external modules in makefile format.
$(build_p)external.m.dep : $(ext_modmap_list) | $(build_ndot)
	$(due_to)
	$(bin)map2make.sh -o '$@' $(call sq,$^)
	$(spacer)

# Included header units must be available during dependency scan. Preparing the header mapper option.
ifneq ($(hcache),gcm.cache)
  hmap_opt ::= $(if $(request_header_translation),-fmodule-mapper='$(build_p)header-map.modm')
else
  hmap_opt ::=
endif

# Stage 1: Generate dependency files (%.dep)

# The depfile rules have direct dependencies to imported module unit files,thus a update of the header-map.modm
# timestamp should not trigger the depfile rule. So there is no dependency to the header-map.modm required.
$(depfiles) : $(bbd_p)%.dep : %
	$(due_to)
	$(CXX) '$<' -MM -MF '$@' -MQ '$@' $(hmap_opt) -fdeps-format=p1689r5 -fdeps-file='$(bbd_p)$*.ddi' -fdeps-target='$(bbd_p)$*.o' -c $(CXXFLAGS) $(CPPFLAGS) $(TARGET_ARCH) $(infoflags)
ifeq ($(CXX_SIMPLE_MAPPING),)
	$(bin)p1689_to_make.sh -s -u -y '$(bbd_p)$*.ddi' '$(bbd_p)$*.dep' '$(bbd_p)$*.o' '$<'
else
	$(bin)p1689_to_make.sh -s -y -c '$(CXX_MODULE_CACHE)/$<.gcm' '$(bbd_p)$*.ddi' '$(bbd_p)$*.dep' '$(bbd_p)$*.o' '$<'
endif
	$(spacer)
# TODO: Use -M or -MM ?

.SECONDEXPANSION :

# Appending directory prerequisites to depfile rules.
$(depfiles) : $(bbd_p)%.dep : | $$(if $$(call neq,$$(@D),.),$$(@D))

# Stage 2: Generate object files (%.o)

# Including the provided modules database in variable CXX_SRC_OBJ_MOD_IF_LIST,
# 1. the header dependency rules and the module dependency rules,
# 2. the provided modules database (CXX_SRC_OBJ_MOD_IF_LIST),
# 3. the header units database (CXX_UNIT_CMI_LIST),
# 4. the external modules database (CXX_MOD_CMI_LIST).
# CXX_MOD_require1_CMI variables are resolved during secondary expansion.
# Prefer simple variable flavor for database variables.
CXX_SRC_OBJ_MOD_IF_LIST ::=
CXX_UNIT_CMI_LIST ::=
CXX_MOD_CMI_LIST ::=

ifeq ($(cleanup),)

  # Including the provided modules database.
  # CXX_MOD_require1_CMI variables are resolved during secondary expansion.
  # The rules may require the 'mmap' function.
  include $(depfiles)

  # Include header units database.
  ifneq ($(request_header_translation),)
    include $(build_p)header-map.m.dep
  endif

  # Include the external modules database.
  include $(build_p)external.m.dep

  ifneq ($(verbose),)
    $(info CXX_MOD_CMI_LIST ::=)
    $(foreach var,$(CXX_MOD_CMI_LIST),$(info $(tab)$(var)))

    $(info CXX_UNIT_CMI_LIST ::=)
    $(foreach var,$(CXX_UNIT_CMI_LIST),$(info $(tab)$(var)))

    $(info CXX_SRC_OBJ_MOD_IF_LIST ::=)
    $(foreach var,$(CXX_SRC_OBJ_MOD_IF_LIST),$(info $(tab)$(var)))
  endif
endif

# Generating the modulemap variable...
modulemap ::=

# Macro mcache_2_hcache expands to the cache prefix of header CMI files.
# Using local variable:
#    cmi - the header CMI file name
ifeq ($(mcbd),$(hcache))
  mcache_2_hcache ::=
else
  mcache_2_hcache ::= $(call rel_path,$(mcbd),,$(hcache),)
endif
$(if $(verbose),$(info mcache_2_hcache = '$(mcache_2_hcache)'))

# Macro strip_mcache_root strips the cache root from a header CMI file.
ifneq ($(CXX_USE_MMAP_ROOT),)
  # Using the $root statement in mapper file.
  strip_mcache_root = $(patsubst $(mcbd_p)%,%,$(mcache_2_hcache))
else
  # Using an empty $root statement in mapper file.
  strip_mcache_root = $(mcache_2_hcache)
endif

# ... for header cmi files.
ifeq ($(strip $(CXX_UNIT_CMI_LIST)),)
  $(if $(verbose),$(info No header CMI database!))
endif
# Provided local variables:
#    mod - the module name (logical header name)
#    cmi  - cmi name
#    cmi_str - cmi file name with module cache prefix and root stripped.
$(foreach line,$(CXX_UNIT_CMI_LIST),\
  $(let mod cmi,$(subst ;, ,$(line)),\
    $(let cmi_str,$(strip_mcache_root),\
      $(eval modulemap += $$(mod);$$(cmi_str))\
    )\
  )\
)

# Generate the dependency variables and the module map for external provided modules.
ifeq ($(strip $(CXX_MOD_CMI_LIST)),)
  $(if $(verbose),$(info No external module database!))
endif
# Provided local variables:
#    mod - the module name
#    modi - internal module name (colon is replaced with dash)
#    cmi  - cmi name; Must be an absolute path
$(foreach line,$(CXX_MOD_CMI_LIST),\
  $(let mod cmi,$(subst ;, ,$(line)),\
    $(let modi,$(subst :,-,$(mod)),\
      $(if $(CXX_MOD_$(modi)_CMI),\
        $(call warning_col,Duplicate module $(mod) in external modules!)\
      )\
      $(if $(verbose),$(info CXX_MOD_$(modi)_CMI ::= $(cmi)))\
      $(eval CXX_MOD_$$(modi)_CMI ::= $$(cmi))\
      $(eval modulemap += $$(mod);$$(cmi))\
      $(if $(patsubst /%,,$(cmi)),\
        ,\
        $(call warning_col,Relative CMI file in external modules database: $(cmi))\
      )\
    )\
  )\
)

# We need a mapper file if we use a non default module mapping.
map_opt ::= $(if $(user_mapping),-fmodule-mapper='$(build_p)module-map.modm')

# We add the mapper file to the prerequisites of object file rules. When the mapper file
# has substantial changes, all object files and CMI files must be re build.
# As an improvement we may use individual mapper files for each object file.
map_dep ::= $(if $(user_mapping),$(build_p)module-map.modm)

# Variable modul_rule_template expands to the grouped target rule for module units including recipe.
# Using the following local variables as input.
#    src - source file name
#    obj - object name
#    dep - depfile name
#    cmi - cmi file name
# These local variables are not valid during secondary expansion.
ifeq ($(CXX_SIMPLE_MAPPING),)
  define modul_rule_template
  $(if $(verbose),$(info Module rule:$(nl)$(tab)$(obj) $(cmi) &: $(src) $(dep) $(map_dep) | $(mcbd_ndot)))

  $$(obj) $$(cmi) : my_obj ::= $$(obj)
  $$(obj) $$(cmi) &: $$(subst $$$$,$$$$$$$$,$$(src) $$(dep)) $$$$(map_dep) | $$$$(mcbd_ndot)
	$$(due_to)
	$$(CXX) -o '$$(my_obj)' '$$<' -c $$(map_opt) $$(CXXFLAGS) $$(CPPFLAGS) $$(TARGET_ARCH) $$(infoflags)
	$(spacer)
  endef
else
  modul_rule_template = # Rules for module units are provided as 'Pattern Rule'.
endif

# Macro expands to the CMI file name with cache root stripped.
# Using the following local variables as input.
#    cmi - cmi file name
ifneq ($(CXX_USE_MMAP_ROOT),)
  strip_mcache_root = $(patsubst $(mcbd_p)%,%,$(cmi))
else
  strip_mcache_root = $(cmi)
endif

$(if $(verbose),$(info ))

# Generating rules for module sources, module variables and module map and check for duplicate module.
# Provided local variables:
#    src - source file name
#    mod - the module name
#    is_if - is interface (0/1)
#    modi - internal module name (colon is replaced with dash)
#    cmi  - cmi name
#    cmi_str - cmi name stripped
#    obj - object name
#    dep - depfile name
# Ensure the simply expanded variable flavor for the output variables.
modsources ::=
nomodsources ::=
ifeq ($(strip $(CXX_SRC_OBJ_MOD_IF_LIST)),)
  $(if $(verbose),$(info No module database!))
endif
$(foreach line,$(CXX_SRC_OBJ_MOD_IF_LIST),\
  $(let src obj mod is_if,$(subst ;, ,$(line)),\
    $(if $(subst -,,$(mod)),\
      $(let modi cmi dep,$(subst :,-,$(mod)) $(call get_cmi_name,$(mod),$(src)) $(bbd_p)$(src).dep,\
        $(let cmi_str,$(strip_mcache_root),\
          $(if $(CXX_MOD_$(modi)_CMI),\
            $(call warning_col,Duplicate module $(mod) in source unit $(src).)\
          )\
          $(if $(verbose),$(info CXX_MOD_$(modi)_CMI ::= $(cmi)))\
          $(eval CXX_MOD_$$(modi)_CMI ::= $$(cmi))\
          $(eval modsources += $$(src))\
          $(eval modulemap += $$(mod);$$(cmi_str))\
          $(eval $(modul_rule_template))\
        )\
      )\
    ,\
      $(eval nomodsources += $$(src))\
    )\
  )\
)
# NOTE: Generate only a warning, rather than an error, if modules appear more than once.
# Otherwise, the build process could get stuck.
$(if $(not_silent),$(info modsources = '$(modsources)'$(nl)nomodsources = '$(nomodsources)'))

nomodobjects ::= $(addprefix $(bbd_p),$(addsuffix .o,$(nomodsources)))
$(if $(verbose),$(info nomodobjects = '$(nomodobjects)'))

$(if $(not_silent),$(info ))

# Generate 'Pattern Rules' for for module units if Simple Mapping is activated.
ifneq ($(CXX_SIMPLE_MAPPING),)
  $(bbd_p)%.o $(mcbd_p)%.gcm : % $(subst $$,$$$$,$(bbd_p))%.dep $$(map_dep) | $$(call cat_dir,$$(mcbd),$$(*D))
	$(due_to)
	$(CXX) -o '$(bbd_p)$*.o' '$<' -c $(map_opt) $(CXXFLAGS) $(CPPFLAGS) $(TARGET_ARCH) $(infoflags)
	$(spacer)
endif

# Generating 'Static Pattern Rules' for non module units.
$(nomodobjects) : $(bbd_p)%.o : % $(subst $$,$$$$,$(bbd_p))%.dep $$(map_dep)
	$(due_to)
	$(CXX) -o '$@' '$<' -c $(map_opt) $(CXXFLAGS) $(CPPFLAGS) $(TARGET_ARCH) $(infoflags)
	$(spacer)

# Creating all build directories.
ifneq ($(bbd),.)
  all_build_dirs ::= $(bbd_ndot) $(addprefix $(bbd_p),$(buildsub_ndot))
  $(if $(verbose),$(info all_build_dirs = '$(all_build_dirs)'))
  # the unique list of directory parts with trailing slash removed
  all_build_dir_parts ::= $(patsubst %/,%,$(sort $(foreach path,$(all_build_dirs),$(call all_dirs,$(path)/))))
  $(if $(verbose),$(info all_build_dir_parts = '$(all_build_dir_parts)'))

  $(all_build_dir_parts) : % : | $$(@D)
	$(run_tgt)
	$(if $(patsubst %..,,$@),$(MKDIR) $(verbose) '$@')
	$(spacer)
else
  $(if $(verbose),$(info Storing build files in source directories.))
endif

# Creating all cmi directories.
ifneq ($(mcbd),.)
  ifneq ($(bbd),$(mcbd))
    all_cmi_dirs ::= $(mcbd_ndot) $(addprefix $(mcbd_p),$(cmisub_ndot))
    $(if $(verbose),$(info all_cmi_dirs = '$(all_cmi_dirs)'))

    all_cmi_dir_parts ::= $(patsubst %/,%,$(sort $(foreach path,$(all_cmi_dirs),$(call all_dirs,$(path)/))))
    $(if $(verbose),$(info all_cmi_dir_parts = '$(all_cmi_dir_parts)'))

    $(all_cmi_dir_parts) : % : | $$(@D)
	$(run_tgt)
	$(if $(patsubst %..,,$@),$(MKDIR) $(verbose) '$@')
	$(spacer)
  else
    $(if $(verbose),$(info Storing cmi files in build directories.))
  endif
else
  $(if $(verbose),$(info Storing cmi files in source directories.))
endif

# Cleanup
clean : builddirs_q ::= $(call sq,$(addprefix $(bbd_p),$(buildsub)))
ifneq ($(CXX_SIMPLE_MAPPING),)
  clean : cmidirs_q ::= $(call sq,$(addprefix $(mcbd_p),$(cmisub)))
endif
clean :
	$(call echo_i,Cleanup...)
	$(RM) $(verbose) '$(build_p)$(TARGET)'
	$(RM) $(verbose) $(addsuffix /*.o,$(builddirs_q))
	$(RM) $(verbose) $(addsuffix /*.dep,$(builddirs_q))
	$(RM) $(verbose) $(addsuffix /*.dep~,$(builddirs_q))
	$(RM) $(verbose) $(addsuffix /*.ddi,$(builddirs_q))
	$(RM) $(verbose) '$(build_p)module-map.modm' '$(build_p)external.m.dep'
ifneq ($(CXX_SIMPLE_MAPPING),)
  # Simple module mapping requires a separate header cache directory.
  # This recipe may delete header cmi files, thus separate header cache is preferred.
	$(RM) $(verbose) $(addsuffix /*.gcm,$(cmidirs_q))
else
	$(RM) $(verbose) '$(mcbd_p)'*.gcm
endif
	$(spacer)

# Purge directories.
purge : clean
	$(call echo_i,Purge...)
	$(RMDIR) $(verbose) '$(build_ndot)' '$(mcache_ndot)'
	$(spacer)

# Writing the module-map only if the content has changed.
# NOTE: Trailing spaces are significant in GCC module map format.
ifeq ($(cleanup),)

  ifneq ($(build),.)
    ifeq ($(wildcard $(build)),)
      $(call warning_col,Build directory '$(build)' does not exist. Creating dir.)
      temp ::= $(shell $(MKDIR) $(verbose) '$(build)')
      $(if $(not_silent),$(info $(temp)))
    endif
  endif

  ifneq ($(CXX_USE_MMAP_ROOT),)
    map_root = $$root $(mcbd)$(nl)
  else
    map_root = $$root$(nl)
  endif

  modulemap_subst = $(subst ;, ,$(subst $(space),$(nl),$(modulemap)))

  # The empty $root statement in the first line helps to distinguish empty module maps
  # from non existing module map file.
  modulemap_new ::= $(map_root)$(modulemap_subst)
  modulemap_old ::= $(file < $(build_p)module-map.modm)

  ifneq ($(modulemap_new),$(modulemap_old))
    $(if $(not_silent),$(info Writing $(build_p)module-map.modm!))
    $(file > $(build_p)module-map.modm,$(modulemap_new))
  else
    $(if $(not_silent),$(info No changes in $(build_p)module-map.modm.))
  endif

endif

$(if $(not_silent),$(info **** END reading $(this_makefile). ****$(nl)))
