#!/usr/bin/env bash

# Some recommended security settings:
unset -f unalias
\unalias -a
unset -f command
IFS=$' \t\n'
#set -o posix;
set -f  # Disable path name expansion.
set -o errexit; set -o errtrace; set -o nounset; set -o pipefail

usage="usage: ${0##*/} -o <dbmfile> [OPTION]... [--] [mapper-in [mapper-in ]]"

myhelp() {
	cat <<-EOF

	Read external module mapper files and build the module database for external modules in make format.

	${usage}

	    Parameters:
	        mapper-in     : Mapper file input.

	    Options:
	        -h            : Help
	        -v            : Verbose
	        -o <dbmfile>  : Output with module database in makefile format (*.m.dep).
	        -n <var>      : The variablen name to be used in output. (Default: CXX_MOD_CMI_LIST)

	EOF
}

bin="${0%/*}"
source -p "${bin}" utils.sh

verbose=
out=
name=CXX_MOD_CMI_LIST
while getopts 'hvo:n:' arg; do
	case ${arg} in
		h) myhelp; exit 0;;
		v) verbose=1;;
		o) out="${OPTARG}";;
		n) name="${OPTARG}";;
		\?) error "Illegal option or missing argument !" 2 "$usage";;
		*) error "Failure in option processing" 1
	esac
done
readonly verbose out name

[[ ${OPTIND} -gt 1 ]] && shift $((OPTIND-1))

if [ -n "${verbose}" ]; then
	echo "out=${out}"
	echo "name=${name}"
	echo "mapper-in='$*'"
	echo
fi

[ -z "${out}" ] && error "Missing option -o dbmfile  !" 2 "${usage}"
echo '# Generated file.' > "${out}"

while [ $# -gt 0 ]; do
	[ -z "${verbose}" ] || echo "Reading mapper file: $1"
	read_mmap "$1"
	declare -i i
	for ((i=0;i<${#read_mmap_cmi[*]};i++)); do
		src="${read_mmap_src[i]}"
		cmi="${read_mmap_cmi[i]}"
		echo "${name} += ${src};${cmi}"
	done >> "${out}"
	shift
done

exit 0
