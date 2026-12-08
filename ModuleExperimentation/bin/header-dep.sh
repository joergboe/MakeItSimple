#!/usr/bin/env bash

# Some recommended security settings
unset -f unalias
\unalias -a
unset -f command
IFS=$' \t\n'
#set -o posix;
set -f  # Disable path name expansion.
set -o errexit; set -o errtrace; set -o nounset; set -o pipefail

command=${0##*/}
usage="usage: ${command} [-h|-v].. [--] mapper-in depfile-in depfile-in project-dir depfile-out"

myhelp() {
	cat <<-EOF

	Build the the module dependencies for header units.

	${usage}

	    Parameters:
	        mapper-in    : A file with the system header database <source> <cmi>
	        depfile-in    : The input dependency information of one unit. The unit name
	        project-dir   : Absolute path of current directory from make (without trailing slash!).
	        depfile-out   : The input file with header dependencies in make format

	    Options:
	        -h        : Help
	        -v        : Verbose
	        -p        : Write a phony rule for the first prerequisite.

	1) The scrip reads the mapping file mapper-in. The first line may contain the \$root definition or not.

	    \$root cache-dir
	    src1 cmi1
	    src2 cmi2
	
	6) The script scans the (header) dependencies of a header unit (the first rule). If a dependency exists in the
	   mapping  database, a rule with the dependend cmi file is added:

	        <my-cmi> : <dpendency-cmi1> <dpendency-cmi2>

	   The rule is escaped according to the make rules.
	   Dollar signs are doubled.
	   Special characters (space, tab, hash-mark and colon) are escaped by one backslash.
	   Backslashes before special characters are doubled.

	EOF
}

bin="${0%/*}"
source -p "${bin}" utils.sh

verbose=
phony=
while getopts 'hvp' arg; do
	case ${arg} in
		h) myhelp; exit 0;;
		v) verbose=1;;
		p) phony=1;;
		\?) error "Illegal option or missing argument !" 2 "$usage";;
		*) error "Failure in option processing" 1
	esac
done
readonly verbose phony

[ -z "${verbose}" ] || echo "Option phony='${phony}'"

[[ ${OPTIND} -gt 1 ]] && shift $((OPTIND-1))

if [[ $# -lt 4 ]]; then
	error "At least 4 position parameters required $# given!" 2 "$usage"
fi

readonly mapper_in="$1" depfile_in="$2" project_dir="$3" depfile_out="$4"

shift 4

if [ -n "${verbose}" ]; then
	for x in mapper_in depfile_in project_dir depfile_out; do
		echo "${x}=${!x}"
	done
	echo
fi

for x in mapper_in depfile_in project_dir depfile_out; do
	if [[ -z ${!x} ]]; then
		error "Parameter $x must not be empty!" 2 "$usage"
	fi
done

if [[ ${project_dir} = */ ]]; then
		error "${project_dir} must not end with /!" 2 "$usage"
	fi

if [[ ${project_dir} != /* ]]; then
	error "project_dir '${project_dir}' must be an absolute path" 2 "$usage"
fi

# The database over all header files to translate.
# Key is the source/header file; Value is the cmi file to generate.
declare -A src_cmi=() # The database [src]->cmi

[[ -r "${mapper_in}" ]] || error "file '${mapper_in}' is not readable!" 2 "$usage"
[ -z "${verbose}" ] || echo "Scanning mapfile '${mapper_in}'"

# Reading the mapper file.
first_line=1
root=
while read -r -a arr; do

	if [[ -n ${first_line} ]]; then
		first_line=
		if [[ ${#arr[*]} -gt 0 && ${arr[0]} = \$root ]]; then
			if [[ ${#arr[*]} -gt 1 ]]; then
				root="${arr[1]}"
				if [[ "${root}" = '.' ]]; then
					root=
				fi
			fi
			[ -z "${verbose}" ] || echo "Using cache root '${root}'"
			continue
		fi
		[ -z "${verbose}" ] || echo "No cache root found."
	fi

	[[ ${#arr[*]} -ne 2 ]] && warning "Ignored line in mapfile '${arr[*]}'"
	src="${arr[0]/#.\//}"
	if [ -n "${root}" ]; then
		cmi="${root}/${arr[1]}"
	else
		cmi="${arr[1]}"
	fi
	src_cmi+=(["${src}"]="${cmi}")

done < "${mapper_in}"
[ -z "${verbose}" ] || { declare -p src_cmi; echo; }

# Scans the (header) dependencies of a header unit (the first rule). If a dependency exists in the
# mapping database, a rule with the dependend cmi file is added.

[ -z "${verbose}" ] || echo "scanning2 '${depfile_in}'"

# Reading the complete first rule.
get_prerequisites "${depfile_in}"

# Get the list of all from prerequisites. Using the the GNU make quoting scheme for white space.
scan_prerequisites "${get_prerequisites_result}" ''

# If any of the header files in scan_prerequisites_result is key in the list src_cmi a dependency rule is generated.
# <my-cmi> : <dpendency-cmi1> <dpendency-cmi2>

target=
declare -a prerequisites_found=()

for ((i=0;i<${#scan_prerequisites_result[*]};i++)); do
	preq="${scan_prerequisites_result[i]}"
	[ -z "${verbose}" ] || echo "Checking preq #$i '${preq}'"
	set +o nounset
	temp="${src_cmi["${preq}"]}"
	set -o nounset
	if [[ i -eq 0 ]]; then
		if [ -z "${temp}" ]; then
			errexit "Source #1 '${preq}' not found in src_cmi mapper!" 1
		fi
		target="${temp}"
	else
		if [[ -n ${temp} ]]; then
			# The header preq was literally found in database.
			rule+=" ${temp}"
			prerequisites_found+=( "${temp}" )
		else
			if [[ ${preq} == /* ]]; then # preq is absolute - check whether we have the relative pathname in db
				relative_path="$(realpath --relative-to="${project_dir}" "${preq}")"
				[ -z "${verbose}" ] || echo "Checking relative_path='${relative_path}'"
				set +o nounset
				temp="${src_cmi["${relative_path}"]}"
				set -o nounset
				if [[ -n ${temp} ]]; then
					prerequisites_found+=( "${temp}" )
				fi
			else # preq is relative - check whether we have the absolute pathname in cache
				abs_path="${project_dir}/${preq}"
				[ -z "${verbose}" ] || echo "Checking abs_path='${abs_path}'"
				set +o nounset
				temp="${src_cmi["${abs_path}"]}"
				set -o nounset
				if [[ -n ${temp} ]]; then
					prerequisites_found+=( "${temp}" )
				fi
			fi
		fi
	fi
done

# Prepare the output file. Ensure at least an empty output file
echo "# This is a generated file. Do not edit!" > "${depfile_out}"

escape_for_rule "${target}" 1
rule="${escape_for_rule_result} :"
p_limit=$((${#prerequisites_found[*]} - 1))
for ((i=0;i<=p_limit;i++)); do
	space_follows=
	if [[ i -lt p_limit ]]; then
		space_follows=1
	fi
	escape_for_rule "${prerequisites_found[i]}" "${space_follows}"
	rule+=" ${escape_for_rule_result}"
done

[ -z "${verbose}" ] || echo "rule '${rule}'"

if [[ p_limit -ge 0 ]]; then
	echo "${rule}" >> "${depfile_out}"
	[ -z "${verbose}" ] || echo "Rule written to '${depfile_out}'."
else
	[ -z "${verbose}" ] || echo "No rule output"
fi

if [[ ${#scan_prerequisites_result[*]} -lt 1 ]]; then
	warning "No prerequisites found!"
else
	if [ -n "${phony}" ]; then
		escape_for_rule "${scan_prerequisites_result[0]}" ''
		rule="${escape_for_rule_result} :"
		[ -z "${verbose}" ] || echo "rule '${rule}'"
		echo "${rule}" >> "${depfile_out}"
	fi
fi

[ -z "${verbose}" ] || echo "Done ${depfile_out}"
exit 0
