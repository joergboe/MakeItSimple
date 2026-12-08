
# Getting the path of this makefile.
this_makefile ::= $(lastword $(MAKEFILE_LIST))
bin ::= $(dir $(this_makefile))

# Prevent `make` from searching for an implicit rule for this file.
.PHONY : $(this_makefile)

# Check whether we need to be quiet.
single_make_options ::= $(firstword -$(MAKEFLAGS))
silent ::= $(findstring s,$(single_make_options))

$(if $(silent),,$(info )$(info **** $(if $(MAKE_RESTARTS),RESTART # $(MAKE_RESTARTS),START) $(this_makefile) in $(CURDIR).))

# Include common functions and variables.
inclfile ::= $(bin)common-definitions.mk
include $(inclfile)
.PHONY : $(inclfile) # Prevent `make` from searching for an implicit rule for this file.
$(if $(common-definitions),,$(call error_col,$(inclfile) not included))

$(if $(verbose_st),$(info MAKEFLAGS='$(MAKEFLAGS)'$(nl)MAKECMDGOALS='$(MAKECMDGOALS)'))

# Place the default target before any before including any user defined project files.
.PHONY : all depend clean purge info header-clean header-depend header-info
all :

.DELETE_ON_ERROR:

# Placing the default goal first.
all :

$(if $(not_silent_st),$(info ))

# Reading configuration from project file and figure out bin directory, build directory and cache directory.
inclfile ::= $(bin)build-configuration.mk
include $(inclfile)
.PHONY : $(inclfile)
$(if $(build-configuration),,$(call error_col,$(inclfile) not included))

header_unit_target ::=
ifneq ($(request_header_translation),)
  header_unit_target ::= $(build_p)header-map.m.dep
  # The 'header unit target' must be triggered all the time, thus we define it .PHONY even if there is#
  # a real file for that target.
  .PHONY : $(header_unit_target)
endif

makefile ::= $(bin)Makefile-mod-2sec.mk
header_makefile ::= $(bin)Makefile-header-units-compact.mk

all depend info : | $(build_ndot) $(header_unit_target)
	$(MAKE) -f '$(makefile)' $@
	$(spacer)

clean :
	$(MAKE) -f '$(makefile)' $@
	$(spacer)

purge:
	$(if $(request_header_translation),$(MAKE) -f '$(header_makefile)' $@)
	$(MAKE) -f '$(makefile)' $@
	$(spacer)

header-clean : clean
	$(MAKE) -f '$(header_makefile)' clean
	$(spacer)

header-depend header-info : | $(build_ndot)
	$(MAKE) -f '$(header_makefile)' $(subst header-,,$@)
	$(spacer)

$(build_p)system/% : FORCE | $(build_ndot)
	$(MAKE) -f '$(header_makefile)' '$@'
	$(spacer)

$(build_p)user/% : FORCE | $(build_ndot)
	$(MAKE) -f '$(header_makefile)' '$@'
	$(spacer)

$(build_p)header-% : FORCE | $(build_ndot)
	$(MAKE) -f '$(header_makefile)' '$@'
	$(spacer)

$(hcache_p),/% : FORCE | $(build_ndot)
	$(MAKE) -f '$(header_makefile)' '$@'
	$(spacer)

$(hcache_p)./% : FORCE | $(build_ndot)
	$(MAKE) -f '$(header_makefile)' '$@'
	$(spacer)

% : FORCE | $(build_ndot) $(header_unit_target)
	$(MAKE) -f '$(makefile)' '$@'
	$(spacer)

$(header_unit_target) : | $(build_ndot)
	$(MAKE) -f '$(header_makefile)' '$@'
	$(spacer)

$(build_ndot) :
	$(run_tgt)
	$(MKDIR) -p $(verbose) '$@'
	$(spacer)

FORCE :: ;

$(if $(not_silent),$(info **** END reading $(this_makefile).$(nl)))
