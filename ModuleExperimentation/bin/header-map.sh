#!/usr/bin/env bash

# Some recommended security settings:
unset -f unalias
\unalias -a
unset -f command
IFS=$' \t\n'
#set -o posix;
set -f  # Disable path name expansion.
set -o errexit; set -o errtrace; set -o nounset; set -o pipefail

command=${0##*/}
usage="usage: ${command} [OPTION]... [--] mapper-out depfile-out project-dir build-dir-sys build-dir-user
	                                    depfile-suffix cache-dir cmi-suffix [depfile-in [depfile-in [...]]]"

myhelp() {
	cat <<-EOF

	Build the header mapper file and make database.

	${usage}

	    Parameters:
	        mapper-out    : A file with the system header database <source> <cmi>
	        depfile-out   : The input file with header dependencies in make format
	        project-dir   : Absolute path of current directory from make (without trailing slash!).
	        build-dir-sys : Prefix path for system header unit depfiles.
	        build-dir-user: Prefix path for user header unit depfiles.
	        depfile-suffix: Filename suffix for depfiles.
	        cache-dir     : The CMI-cache directory.
	        cmi-suffix    : Filename suffix for CMI-files.
	        depfile-in    : The input dependency information of one unit. The unit name

	    Options:
	        -h        : Help
	        -v        : Verbose
	        -r        : Root - use the \$root statement in the first line in 'mapper-out'

	1) This script looks in depfile-in for the first prerequisite in the first rule which is the
	source file name.

	2) The module name (logical name) is constructed from the source file name:
	    Absolute source file:
	        mod=/usr/include/c++/16/iostream
	        mod=/home/src/sample/../module.h
	    Relative source file:
	        mod=./header2.h
	        mod=./incl/header2.h
	        mod=./incl/../header2.h
	        mod=./../header2.h

	3) The CMI file name is constructed from the module name. Dot characters in the module name are
	replaced by commas.
	
	    Absolute source file:
	        cmi=<cache-dir>/.<module-name-repl><cmi-suffix>
	        src=/usr/include/c++/16/iostream    cmi=gcm.cache/./usr/include/c++/16/iostream.gcm
	        src=/home/src/sample/../module.h    cmi=gcm.cache/./home/src/sample/,,/module.h.gcm
	    Relative source file:
	        cmi=<cache-dir>/<module-name-repl><cmi-suffix>
	        src=header2.h          cmi=gcm.cache/,/header2.h.gcm
	        src=incl/../header2.h  cmi=gcm.cache/,/incl/,,/header2.h.gcm
	        src=../header2.h       cmi=gcm.cache/,/,,/header2.h.gcm

	4) Output the variable CXX_KIND_UNIT_SRC_MOD_CMI_LIST

	The output in one line of the form:

	        CXX_KIND_UNIT_SRC_MOD_CMI_LIST += <kind>;<unit name>;<source name>;<logical module>;<cmi name>

	    kind           : The kind of the unit: system or user.
	    unit name      : The unit name is the name of defile-in with depfile suffix removed.
	    source name    : The source file name from the first prerequisite in depfile
	    logical module : The logical module name. The source name if the source path is absolute. If the source path is
	                     relative and does not begin with a dot, a ‘./’ directory is prepended.
	    cmi            : The CMI file name: <cache>/<logical module>.<ext>. Internal ‘..’ or '.' components are
	                     translated to ‘,,’ or '.' in logical module.

	    The output is escaped according to the make rules.
	    Dollar signs are doubled, and hash-mark is escaped by one backslash.
	    Backslashes before hash-mark are doubled.

	5) The scrip builds the mapping file mapper-out.

	  With option -r:
	    \$root cache-dir
	    src1 cmi1_wo_cache_dir
	    src2 cmi2_wo_cache_dir

	  Without option -r:
	    src1 cmi1
	    src2 cmi2

	EOF
}

bin="${0%/*}"
source -p "${bin}" utils.sh

verbose=
root_line=
while getopts 'hvr' arg; do
	case ${arg} in
		h) myhelp; exit 0;;
		v) verbose=1;;
		r) root_line=1;;
		\?) error "Illegal option or missing argument !" 2 "$usage";;
		*) error "Failure in option processing" 1
	esac
done
readonly verbose

[[ ${OPTIND} -gt 1 ]] && shift $((OPTIND-1))

if [[ $# -lt 8 ]]; then
	error "At least 8 position parameters required $# given!" 2 "${usage}"
fi

readonly mapper_out="$1" depfile_out="$2" project_dir="$3"
build_dir_sys="$4" build_dir_user="$5"
readonly depfile_suffix="$6"
cache_dir="$7"
readonly cmi_suffix="$8"

shift 8

if [ -n "${verbose}" ]; then
	echo "root_line=${root_line}"
	for x in mapper_out depfile_out project_dir build_dir_sys build_dir_user depfile_suffix cache_dir cmi_suffix; do
		echo "${x}=${!x}"
	done
	echo
fi

for x in mapper_out depfile_out depfile_suffix cmi_suffix build_dir_sys build_dir_user; do
	if [[ -z ${!x} ]]; then
		error "Parameter $x must not be empty!" 2 "${usage}"
	fi
done

for x in project_dir build_dir_sys build_dir_user cache_dir; do
	if [[ ${!x} = */ ]]; then
		error "${x} must not end with /!" 2 "${usage}"
	fi
done

if [[ ${project_dir} != /* ]]; then
	warning "project_dir '${project_dir}' must be an absolute path"
fi

if [[ ${cache_dir} = '.' ]]; then
	cache_dir=
fi
readonly cache_dir

for x in build_dir_sys build_dir_user; do
	if [[ ${!x} = .* ]]; then
		error "${x} must not contain the dot directory!" 2 "${usage}"
	fi
done

build_dir_sys_p="${build_dir_sys}/"
build_dir_user_p="${build_dir_user}/"
cache_dir_p=
[ -n "${cache_dir}" ] && cache_dir_p="${cache_dir}/"

readonly build_dir_sys_p build_dir_user_p cache_dir_p
unset build_dir_sys build_dir_user

if [ -n "${verbose}" ]; then
	echo "build_dir_sys_p='${build_dir_sys_p}'"
	echo "build_dir_user_p='${build_dir_user_p}'"
	echo "cache_dir_p='${cache_dir_p}'"
	echo
fi

if [ "${build_dir_sys_p}" = "${build_dir_user_p}" ]; then
	error "build_dir_sys and build_dir_user must denote different directories!" 2 "${usage}"
fi

# Prepare the output file. Ensure at least an empty output file
echo "# This is a generated file. Do not edit!" > "${depfile_out}"

# The database over all header files to translate.
# Key is the (source) header file; Value is the CMI file to generate.
declare -A src_cmi=() # The database [src]->cmi

if [[ -n ${root_line} ]]; then
	mapper="\$root ${cache_dir}"$'\n'
else
	mapper=
fi

for ((findex=1; findex<=$#; findex++)); do
	inp="${!findex}"
	[ -z "${verbose}" ] || echo "scanning #${findex} '${inp}'"
	[[ -r "${inp}" ]] || error "file '${inp} is not readable!" 2 "${usage}"

	# Reading the complete first rule.
	get_prerequisites "${inp}"

	# Get the first word from prerequisites.
	scan_prerequisites "${get_prerequisites_result}" stop

	src=
	if [[ ${#scan_prerequisites_result[*]} -ne 1 ]]; then
		warning "No valid rule found in '${inp}'!"
		break
	else
		src="${scan_prerequisites_result[0]}"
	fi
	[ -z "${verbose}" ] || echo "src='${src}'"

	if [[ -z ${src} ]]; then
		warning "No valid rule found in '${inp}'!"
		break
	fi

	if [[ ${src} == /* || ${src} == ./* || ${src} == ../* ]]; then
		logname="${src}"
	else
		logname="./${src}"
	fi
	[ -z "${verbose}" ] || echo "logname='${logname}'"
	# Replacing /../ with /,,/ in CMI file component.
	temp="${logname//\/..\//\/,,\/}"
	[ -z "${verbose}" ] || echo "temp='${temp}'"
	# Replacing /./ with /,/ in cmi file component.
	temp2="${temp//\/.\//\/,\/}"
	[ -z "${verbose}" ] || echo "temp2='${temp2}'"
	# Replacing ./ with ,/ at beginning.
	temp3="${temp2/#.\//,\/}"
	[ -z "${verbose}" ] || echo "temp3='${temp3}'"
	# complete cmi name
	if [[ ${temp3} == /* ]]; then
		wo_cache=".${temp3}${cmi_suffix}" # Emulate the default gcc mapper.
	else
		wo_cache="${temp3}${cmi_suffix}"
	fi
	cmi="${cache_dir_p}${wo_cache}"
	[ -z "${verbose}" ] || echo "cmi='${cmi}'"

	src_cmi[$src]="${cmi}"
	if [[ -n ${root_line} ]]; then
		mapper+="${logname} ${wo_cache}"$'\n'
	else
		mapper+="${logname} ${cmi}"$'\n'
	fi

	# Get the unit name and kind from depfile-in.
	if [[ ${inp} = ${build_dir_sys_p}?* ]]; then
		kind=system
		tmp="${inp#"${build_dir_sys_p}"}"
	elif [[ ${inp} = ${build_dir_user_p}?* ]]; then
		kind=user
		tmp="${inp#"${build_dir_user_p}"}"
	else
		error "Input file '${inp}' must be either in system build dir '${build_dir_sys_p}' or user build dir '${build_dir_user_p}'!" \
		2 "${usage}"
	fi
	unit="${tmp%"${depfile_suffix}"}"

	escape_for_assign "${kind};${unit};${src};${logname};${cmi}"

	# Write variable CXX_UNIT_SRC_MOD_CMI_KIND_LIST
	the_var="CXX_KIND_UNIT_SRC_MOD_CMI_LIST += ${escape_for_assign_result}"
	echo "${the_var}" >> "${depfile_out}"
done
[ -z "${verbose}" ] || declare -p src_cmi

# Write the mapper file.
echo -n "${mapper}" > "${mapper_out}~"
if diff "${mapper_out}~" "${mapper_out}" &> /dev/null; then
	rm "${mapper_out}~"
else
	mv "${mapper_out}~" "${mapper_out}"
fi

[ -z "${verbose}" ] || echo "Done ${depfile_out}"
exit 0
