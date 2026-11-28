# The projects with C++ modules using secondary expansion
# see: Skeleton-Makefile2sec-auto.mk

# The makefile implements 2 custom module mappings:
#    If CXX_SIMPLE_MAPPING is undefined the name of the cmi file is         modulecache/<modulname>.gcm
#    If CXX_SIMPLE_MAPPING has a nonempty value the name of the cmi file is modulecache/<sourcefile>.gcm

# With CXX_SIMPLE_MAPPING=1:
# Problem with grouped pattern rule dependency propagation. (delete src1.o src2.o)

.DEFAULT_GOAL ::= all

# Getting the path of this makefile.
this_makefile ::= $(lastword $(MAKEFILE_LIST))
bin ::= $(dir $(this_makefile))

# Include common functions and variables.
inclfile ::= $(bin)common-definitions.mk
include $(inclfile)
.PHONY : $(inclfile) # Prevent `make` from searching for an implicit rule for this file.
$(if $(common-definitions),,$(error $(red)ERROR: $(inclfile) not included$(res)))

$(if $(silent),,$(nl)$(info **** $(if $(MAKE_RESTARTS),RESTART # $(MAKE_RESTARTS),START) $(this_makefile).))

# Removing all the built-in pattern rules.
MAKEFLAGS += -r
$(call info_d,MAKEFLAGS='$(MAKEFLAGS)')
$(call info_d,MAKECMDGOALS='$(MAKECMDGOALS)')

# Place the default target before any before including any user defined project files.
#.PHONY : all
#all : all_

.DELETE_ON_ERROR:

# Prevent `make` from searching for an implicit rule for this file.
.PHONY : $(this_makefile)

# Checking the command line goals.
cleanup_goals = clean purge info
goals ::= $(MAKECMDGOALS)
# The variable cleanup is also used to prevent re-starts in cleanup case.
cleanup ::= $(filter $(cleanup_goals),$(goals))
ifneq ($(cleanup),)
  ifneq (,$(filter-out $(cleanup_goals),$(goals)))
    $(error $(red)ERROR: The goals '$(cleanup_goals)' must not be used in conjunction with other targets.$(res))
  endif
endif

# Reading configuration from project file and figure out bin directory, build directory and cache directory.
inclfile ::= $(bin)build-configuration.mk
include $(inclfile)
.PHONY : $(inclfile)
$(if $(build-configuration),,$(error $(red)ERROR: $(inclfile) not included$(res)))

# Figuring out source files and directories.
inclfile ::= $(bin)source-configuration.mk
include $(inclfile)
.PHONY : $(inclfile)
$(if $(source-configuration),,$(error $(red)ERROR: source-configuration not included$(res)))

# Module to CMI file mapper function for standard mapping - expands to the cmi file name.
# Input: 1 - Module Name
mmap = $(mcache_p)$(subst :,-,$1).gcm

# Function 'get_cmi_name' expands to the CMI file name for project modules.
# Input: 1 - module name
#        2 - source file name
ifeq ($(CXX_SIMPLE_MAPPING),)
  get_cmi_name = $(call mmap,$1)
else
  get_cmi_name = $(mcache_p)$2.gcm
endif

# If the final target name is not given, the target name is last path component from the current project directory.
TARGET ?= $(lastword $(subst /, ,$(CURDIR)))
$(call info_i,Build target '$(build_p)$(TARGET)'$(nl))

# The target is now known, we can implement the all target.
.PHONY : all
all : $(build_p)$(TARGET)

# Finally link all together. To avoid unnecessary expansion, this rule is placed before .SECONDEXPANSION.
objects ::= $(addprefix $(bbd_p),$(addsuffix .o,$(sources)))
$(call info_d,objects = '$(objects)')
$(build_p)$(TARGET) : $(objects) | $(build_ndot)
	$(due_to)
	$(CXX) -o '$@' $(foreach o,$(objects),'$(o)') $(CXXFLAGS) $(CPPFLAGS) $(LDFLAGS) $(TARGET_ARCH)
	$(call echo_i,All done.)
	$(spacer)

# The (command line) goal 'depend' updates all dependency files.
depfiles ::= $(addprefix $(bbd_p),$(addsuffix .dep,$(sources)))
$(call info_d,depfiles = '$(depfiles)')
.PHONY : depend
depend : $(depfiles)
	$(call echo_i,Dependency files are up to date.)
	$(spacer)

# Generating the module database for external modules in makefile format. (Placement before SECONDEXPANSION)
$(build_p)external.m.dep : $(ext_modmap_list) | $(build_ndot)
	$(due_to)
	$(bin)map2make.sh -o '$@' $(foreach x,$^,'$(x)')
	$(spacer)

# This compiler options make the cmi inclusion verbose.
infoflags ::= $(if $(verbose),-flang-info-include-translate -flang-info-module-cmi)

# Included header units must be available during dependency scan. Preparing the header mapper option.
ifneq ($(hcache),gcm.cache)
  hmap_opt ::= $(if $(request_header_translation),-fmodule-mapper=$(build_p)header-map.modm)
else
  hmap_opt ::=
endif

# TODO: Use -M or -MM ?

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

.SECONDEXPANSION :

# Appending directory prerequisites to depfile rules.
$(depfiles) : $(bbd_p)%.dep : | $$(if $$(call neq,$$(@D),.),$$(@D))

# Stage 2: Generate object files (%.o)

# Mapper File Dependency:
# The object file rules have direct dependencies to imported module unit files and module cmi files,thus a
# update of the 'module-map-h.txt' timestamp should not trigger the this rules.
# However if the external module mapper file has changed, total different cmi files may come into play.
# So there is dependency to the 'module-map-ext.modm' required.
map_dep ::= $(ext_modmap_list)

# Module Mapper Option:
map_opt ::= $(if $(user_mapping),-fmodule-mapper=$(build_p)module-map.modm)
# The content of the module map depends on the configuration of the build and does not change for one
# configuration. So the module map is not a dependency for object files and cmi files.

# Prefer simple variable favor for database variables.
CXX_UNIT_CMI_LIST ::=
CXX_MOD_CMI_LIST ::=
CXX_SRC_OBJ_MOD_IF_LIST ::=

ifeq ($(cleanup),)
  ifneq ($(request_header_translation),)
    # Include header module database.
    include $(build_p)header.m.dep
  endif

  # Include the external modules database: CXX_MOD_CMI_LIST
  include $(build_p)external.m.dep

  # Including the provided modules database: CXX_SRC_OBJ_MOD_IF_LIST.
  # CXX_MOD_require1_CMI variables are resolved during secondary expansion.
  # Rules require mmap function.
  include $(depfiles)

  ifneq ($(verbose),)
    $(info CXX_MOD_CMI_LIST ::=)
    $(foreach var,$(CXX_MOD_CMI_LIST),$(info $(tab)$(var)))

    $(info CXX_UNIT_CMI_LIST ::=)
    $(foreach var,$(CXX_UNIT_CMI_LIST),$(info $(tab)$(var)))

    $(info CXX_SRC_OBJ_MOD_IF_LIST ::=)
    $(foreach var,$(CXX_SRC_OBJ_MOD_IF_LIST),$(info $(tab)$(var)))
  endif
endif

# Macro expands to the prefix for header CMI files.
ifneq ($(CXX_USE_MMAP_ROOT),)
  ifeq ($(mcache),$(hcache))
    mcache_2_hcache ::=
    strip_mcache_root = $(patsubst $(mcache_p)%,%,$(cmi))
  else
    mcache_2_hcache ::= $(shell realpath $(hcache) --relative-to=$(mcbd) --canonicalize-missing)/
    strip_mcache_root = $(cmi)
  endif
else
  mcache_2_hcache ::=
  strip_mcache_root = $(cmi)
endif

# Generate modulemap for header cmi files.
modulemap ::=
ifeq ($(strip $(CXX_UNIT_CMI_LIST)),)
  $(call info_d,No header CMI database!)
endif
$(foreach line,$(CXX_UNIT_CMI_LIST),\
  $(let mod cmi,$(subst ;, ,$(line)),\
    $(let cmi_str,$(strip_mcache_root),\
      $(eval modulemap += $$(mod);$$(mcache_2_hcache)$$(cmi_str))\
    )\
  )\
)

# Generate the dependency variables and the module map for external provided modules.
ifeq ($(strip $(CXX_MOD_CMI_LIST)),)
  $(call info_d,No external module database!)
endif
$(foreach line,$(CXX_MOD_CMI_LIST),\
  $(let mod cmi,$(subst ;, ,$(line)),\
    $(let modi,$(subst :,-,$(mod)),\
      $(if $(CXX_MOD_$(modi)_CMI),\
        $(if $(keep_going),\
          $(warning $(yel)WARNING: Duplicate module $(mod) in external modules!$(res))\
        ,\
          $(error $(red)ERROR: Duplicate module $(mod) in external modules!$(res))\
        )\
      )\
      $(call info_d,CXX_MOD_$(modi)_CMI ::= $(cmi))\
      $(eval CXX_MOD_$$(modi)_CMI ::= $$(cmi))\
      $(eval modulemap += $$(mod);$$(cmi))\
      $(if $(patsubst /%,,$(cmi)),\
        ,\
        $(warning $(yel)WARNING: Relative CMI file in external modules database: $(cmi)$(res))\
      )\
    )\
  )\
)

# Variable modul_rule_template expands to the grouped target rule for module units including recipe.
# Using the following local variables as input.
#    src - source file name
#    obj - object name
#    dep - depfile name
#    cmi - cmi file name
ifeq ($(CXX_SIMPLE_MAPPING),)
  define modul_rule_template
  $(call info_d,generate module rule $(obj) $(cmi) &: $(src) $(dep) $(map_dep) | $(mcbd_ndot))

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
  strip_mcache_root = $(patsubst $(mcache_p)%,%,$(cmi))
else
  strip_mcache_root = $(cmi)
endif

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
modsources ::= # Ensure the simply expanded variable flavor for the output variables.
nomodsources ::=
ifeq ($(strip $(CXX_SRC_OBJ_MOD_IF_LIST)),)
  $(call info_d,No module database!)
endif
$(foreach line,$(CXX_SRC_OBJ_MOD_IF_LIST),\
  $(let src obj mod is_if,$(subst ;, ,$(line)),\
    $(if $(subst -,,$(mod)),\
      $(let modi cmi dep,$(subst :,-,$(mod)) $(call get_cmi_name,$(mod),$(src)) $(bbd_p)$(src).dep,\
        $(let cmi_str,$(strip_mcache_root),\
          $(if $(CXX_MOD_$(modi)_CMI),\
            $(if $(keep_going),\
              $(warning $(yel)WARNING: Duplicate module $(mod) in source unit $(src)$(res))\
            ,\
              $(error $(red)ERROR: Duplicate module $(mod) in source unit $(src)$(res))\
            )\
          )\
          $(call info_d,CXX_MOD_$(modi)_CMI ::= $(cmi))\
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
$(call info_i,modsources = '$(modsources)')
$(call info_i,nomodsources = '$(nomodsources)')

# Generating 'Static Pattern Rules' for non module units.
nomodobjects ::= $(addprefix $(bbd_p),$(addsuffix .o,$(nomodsources)))
$(call info_d,nomodobjects = '$(nomodobjects)')
$(nomodobjects) : $(bbd_p)%.o : % $(subst $$,$$$$,$(bbd_p))%.dep $$(map_dep)
	$(due_to)
	$(CXX) -o '$@' '$<' -c $(map_opt) $(CXXFLAGS) $(CPPFLAGS) $(TARGET_ARCH) $(infoflags)
	$(spacer)

# Generate 'Pattern Rules' for for module units if Simple Mapping is activated.
ifneq ($(CXX_SIMPLE_MAPPING),)
  $(bbd_p)%.o $(mcbd_p)%.gcm : % $(subst $$,$$$$,$(bbd_p))%.dep $$(map_dep) | $$(call cat_dir,$$(mcbd),$$(*D))
	$(due_to)
	$(CXX) -o '$(bbd_p)$*.o' '$<' -c $(map_opt) $(CXXFLAGS) $(CPPFLAGS) $(TARGET_ARCH) $(infoflags)
	$(spacer)
endif

# Writing the module map file module-map.mod - final global module map
ifeq ($(cleanup),)

  ifneq ($(build),.)
    ifeq ($(wildcard $(build)),)
      $(warning $(yel)WARNING: Build directory '$(build)' does not exist.$(res))
      $(call info_i,$(shell $(MKDIR) $(verbose) $(build)))
    endif
  endif

  ifneq ($(CXX_USE_MMAP_ROOT),)
    map_root = $$root $(mcbd)$(nl)
  else
    map_root =
  endif
  # NOTE: Trailing spaces are significant in GCC module map format.
  map_new = $(subst ;, ,$(subst $(space),$(nl),$(modulemap)))

  $(call info_i,Writing the module map file $(build_p)module-map.modm)
  $(file > $(build_p)module-map.modm,$(map_root)$(map_new)$(nl))
endif

$(call info_d,)

# Creating all build directories.
ifneq ($(bbd),.)
  all_build_dirs ::= $(bbd_ndot) $(addprefix $(bbd_p),$(buildsub_ndot))
  $(call info_d,all_build_dirs = '$(all_build_dirs)')
  # the unique list of directory parts with trailing slash removed
  all_build_dir_parts ::= $(patsubst %/,%,$(sort $(foreach path,$(all_build_dirs),$(call all_dirs,$(path)/))))
  $(call info_d,all_build_dir_parts = '$(all_build_dir_parts)')

  $(all_build_dir_parts) : % : | $$(@D)
	$(run_tgt)
	$(if $(patsubst %..,,$@),$(MKDIR) $(verbose) '$@')
	$(spacer)
else
  $(call info_d,Storing build files in source directories.)
endif

# Creating all cmi directories.
ifneq ($(mcbd),.)
  ifneq ($(bbd),$(mcbd))
    all_cmi_dirs ::= $(mcbd_ndot) $(addprefix $(mcbd_p),$(cmisub_ndot))
    $(call info_d,all_cmi_dirs = '$(all_cmi_dirs)')

    all_cmi_dir_parts ::= $(patsubst %/,%,$(sort $(foreach path,$(all_cmi_dirs),$(call all_dirs,$(path)/))))
    $(call info_d,all_cmi_dir_parts = '$(all_cmi_dir_parts)')

    $(all_cmi_dir_parts) : % : | $$(@D)
	$(run_tgt)
	$(if $(patsubst %..,,$@),$(MKDIR) $(verbose) '$@')
	$(spacer)
  else
    $(call info_d,Storing cmi files in build directories.)
  endif
else
  $(call info_d,Storing cmi files in source directories.)
endif

# Cleanup
.PHONY : clean
clean :
	$(call echo_i,Cleanup...)
	$(RM) $(verbose) '$(build_p)$(TARGET)'
	$(RM) $(verbose) $(addprefix $(bbd_p),$(addsuffix /*.o,$(buildsub)))
	$(RM) $(verbose) $(addprefix $(bbd_p),$(addsuffix /*.dep,$(buildsub)))
	$(RM) $(verbose) $(addprefix $(bbd_p),$(addsuffix /*.dep~,$(buildsub)))
	$(RM) $(verbose) $(addprefix $(bbd_p),$(addsuffix /*.ddi,$(buildsub)))
	$(RM) $(verbose) $(build_p)module-map.modm
ifneq ($(CXX_SIMPLE_MAPPING),)
  # Simple module mapping requires a separate header cache directory.
  # This recipe may delete header cmi files, thus separate header cache is preferred.
	$(RM) $(verbose) $(addprefix $(mcbd_p),$(addsuffix /*.gcm,$(cmisub)))
else
	$(RM) $(verbose) $(mcbd_p)*.gcm
endif
	$(spacer)

# Purge directories.
.PHONY : purge
purge : clean
	$(call echo_i,Purge...)
	$(RMDIR) $(verbose) $(build_ndot) $(mcache_ndot)
	$(spacer)

.PHONY : info
info : ;

$(call info_i,**** END reading $(this_makefile).$(nl))
